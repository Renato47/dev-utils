unit netHttpTransport;

interface

uses
  System.Classes,
  System.Diagnostics,
  System.Net.URLClient,
  System.NetConsts,
  System.Net.HttpClient,
  netHttpTypes;

type
  TNetHttpTransport = class
  private
    fClient: THttpClient;
    fCookies: TCookies;
    fCookieOrigin: string;
    fAllowCookies: boolean;
    fMaxRedirects: integer;

    procedure storeCookies(const uri: TURI; const received: TCookiesArray);

    function executeOnce(
      const url: string;
      const headers: TNameValueArray;
      source: TStream;
      var details: THttpRequestInfo;
      const timer: TStopwatch;
      out finishedAt: TDateTime;
      out location: string
      ): IHttpResponse;
  public
    constructor Create;
    destructor Destroy; override;

    procedure connectionTimeout(milliseconds: integer);
    procedure responseTimeout(milliseconds: integer);

    procedure allowCookies(enabled: boolean);
    procedure clearCookies;
    procedure setHandleRedirects(enabled: boolean; maxRedirects: integer);

    function requestHeaders(const url: string; const headers: TNameValueArray): TNameValueArray;
    procedure validateSource(source: TStream);

    function execute(
      const url: string;
      const headers: TNameValueArray;
      source: TStream;
      var details: THttpRequestInfo;
      const timer: TStopwatch;
      out finishedAt: TDateTime
      ): IHttpResponse;
  end;

implementation

uses

{$IFDEF MSWINDOWS}

  Winapi.Windows,
  Winapi.WinSock2,
  Winapi.WinHttp,

{$IF CompilerVersion < 34.0}

  System.Rtti,

{$ENDIF}
{$ENDIF}

  System.SysUtils,
  System.TypInfo,
  netHttpHeaders,
  netHttpUrl,
  netHttpResponse;

const
  maxStoredCookies = 50;
  defaultConnectionTimeout = 10000;
  defaultResponseTimeout = 30000;

  //Seattle can follow HTTP 308 despite HandleRedirects=False. The RTL resets
  //the response stream before replaying the request, even for an empty body.
type
  EHttpReplayBlocked = class(ENetHTTPRequestException);

  TSingleRequestStream = class(TMemoryStream)
  protected
    procedure SetSize(const newSize: int64); override;
  end;

procedure TSingleRequestStream.SetSize(const newSize: int64);
begin
  if newSize = 0 then
    raise EHttpReplayBlocked.Create('Reenvio automatico bloqueado pelo cliente');

  inherited SetSize(newSize);
end;

{$IF Defined(MSWINDOWS) and (CompilerVersion < 34.0)}

//No Seattle a RTL nao expoe os timeouts. A sessao pertence ao TWinHTTPClient.
//Localizar por nome evita depender do deslocamento do campo privado na memoria.
procedure setSessionTimeout(client: THttpClient; option: cardinal; milliseconds: integer);
var
  context: TRttiContext;
  field: TRttiField;
  session: HINTERNET;
begin
  context := TRttiContext.Create;

  try
    field := context.getType(client.classType).getField('FWSession');

    if not assigned(field) or not assigned(field.fieldType) or (field.fieldType.typeKind <> tkPointer) then
      raise ENotSupportedException.Create('Sessao WinHTTP indisponivel para configurar o timeout.');

    session := field.getValue(client).asType<Pointer>;

    if session = nil then
      raise EInvalidOpException.Create('Sessao WinHTTP nao inicializada.');

    if not WinHttpSetOption(session, option, @milliseconds, sizeOf(milliseconds)) then
      raiseLastOSError;

    //O WinHTTP separa a espera pelos cabecalhos da espera por dados.
    if option = WINHTTP_OPTION_RECEIVE_TIMEOUT then
      if not WinHttpSetOption(
        session,
        WINHTTP_OPTION_RECEIVE_RESPONSE_TIMEOUT,
        @milliseconds,
        sizeOf(milliseconds)
        )
      then
        raiseLastOSError;
  finally
    context.free;
  end;
end;

{$ENDIF}

procedure TNetHttpTransport.connectionTimeout(milliseconds: integer);
begin
  if milliseconds <= 0 then
    raise EArgumentOutOfRangeException.Create('O timeout de conexao deve ser positivo.');

{$IF CompilerVersion >= 34.0}

  fClient.connectionTimeout := milliseconds;

{$ELSEIF Defined(MSWINDOWS)}

  setSessionTimeout(fClient, WINHTTP_OPTION_CONNECT_TIMEOUT, milliseconds);

{$ELSE}

  raise ENotSupportedException.Create('Timeout de conexao indisponivel nesta RTL.');

{$IFEND}

end;

procedure TNetHttpTransport.responseTimeout(milliseconds: integer);
begin
  if milliseconds <= 0 then
    raise EArgumentOutOfRangeException.Create('O timeout de resposta deve ser positivo.');

{$IF CompilerVersion >= 34.0}

  fClient.responseTimeout := milliseconds;

{$ELSEIF Defined(MSWINDOWS)}

  setSessionTimeout(fClient, WINHTTP_OPTION_RECEIVE_TIMEOUT, milliseconds);

{$ELSE}

  raise ENotSupportedException.Create('Timeout de resposta indisponivel nesta RTL.');

{$IFEND}

end;

constructor TNetHttpTransport.Create;
begin
  inherited Create;
  fClient := THttpClient.Create;

  fCookies := TCookies.Create;
  fClient.allowCookies := false;
  fClient.handleRedirects := false;
  fClient.AcceptCharSet := 'utf-8';

{$IF Defined(MSWINDOWS) or (CompilerVersion >= 34.0)}

  connectionTimeout(defaultConnectionTimeout);
  responseTimeout(defaultResponseTimeout);

{$ENDIF}

end;

destructor TNetHttpTransport.Destroy;
begin
  fCookies.free;
  fClient.free;

  inherited;
end;

procedure TNetHttpTransport.setHandleRedirects(enabled: boolean; maxRedirects: integer);
begin
  if enabled and (maxRedirects <= 0) then
    raise EArgumentOutOfRangeException.Create('Limite de redirecionamentos deve ser positivo');

  if enabled then
    fMaxRedirects := maxRedirects
  else
    fMaxRedirects := 0;
end;

procedure TNetHttpTransport.clearCookies;
begin
  fCookies.clear;
  fCookieOrigin := '';
end;

procedure TNetHttpTransport.allowCookies(enabled: boolean);
begin
  fAllowCookies := enabled;

  if not enabled then
    clearCookies;
end;

procedure TNetHttpTransport.storeCookies(const uri: TURI; const received: TCookiesArray);
var
  cookie: TCookie;
  i: integer;
begin
  for cookie in received do begin
    if (cookie.name = '')
      or not('.' + uri.host.toLower).endsWith(cookie.domain.toLower)
      or (cookie.secure and not sameText(uri.scheme, 'https'))
    then
      continue;

    for i := fCookies.count - 1 downto 0 do
      if (fCookies[i].name = cookie.name) and (fCookies[i].path = cookie.path)
        and sameText(fCookies[i].domain, cookie.domain) then
        fCookies.delete(i);

    if (cookie.expires = 0) or (cookie.expires > now) then begin
      if fCookies.count >= maxStoredCookies then
        fCookies.delete(0);

      fCookies.add(cookie);
    end;
  end;
end;

function TNetHttpTransport.requestHeaders(const url: string; const headers: TNameValueArray): TNameValueArray;
var
  i: integer;
  cookie: TCookie;
  origin, path, value: string;
  uri: TURI;
begin
  result := headers;

  if not fAllowCookies then
    exit;

  uri := TURI.Create(url);
  origin := uri.scheme + '://' + uri.host + ':' + intToStr(uri.port);

  if not sameText(origin, fCookieOrigin) then begin
    clearCookies;
    fCookieOrigin := origin;
  end;

  if headerIndex(headers, 'Cookie') >= 0 then
    exit;

  path := uri.path;

  if not path.endsWith('/') then
    path := path + '/';

  value := '';

  for i := fCookies.count - 1 downto 0 do begin
    cookie := fCookies[i];

    if (cookie.expires <> 0) and (cookie.expires <= now) then
      fCookies.delete(i)
    else if path.startsWith(cookie.path) then begin
      if value <> '' then
        value := value + '; ';

      value := value + cookie.toString;
    end;
  end;

  if value <> '' then begin
    result := copy(headers, 0, length(headers));
    TNetHttpHeaders.putHeader(result, 'Cookie', value);
  end;
end;

procedure TNetHttpTransport.validateSource(source: TStream);
begin
  if (source.position <> 0) or (source.size < 0) then
    raise EStreamError.Create('Stream sem suporte a posicionamento');

{$IF Defined(MSWINDOWS) and (CompilerVersion < 34.0)}

  if source.size > high(cardinal) then
    raise EStreamError.Create('Arquivo excede o limite de envio do WinHTTP');

{$ENDIF}

end;

function classifyTransportError(const err: Exception; code: integer): THttpErrorType;
begin
  if err is EHttpReplayBlocked then
    exit(heReplayBlocked);

  if err is ENetHTTPCertificateException then
    exit(heCertificate);

  if err is EAbort then
    exit(heCancelled);

  result := heUnknown;

{$IFDEF MSWINDOWS}

  case code of
    ERROR_WINHTTP_TIMEOUT, ERROR_TIMEOUT, WSAETIMEDOUT:
      result := heTimeout;

    ERROR_WINHTTP_CANNOT_CONNECT, ERROR_WINHTTP_CONNECTION_ERROR,
      ERROR_CONNECTION_ABORTED, ERROR_NETNAME_DELETED,
      ERROR_CONNECTION_REFUSED, ERROR_NETWORK_UNREACHABLE,
      ERROR_NOT_CONNECTED, ERROR_HOST_UNREACHABLE, WSAENETDOWN,
      WSAENETUNREACH, WSAENETRESET, WSAECONNABORTED, WSAECONNRESET,
      WSAECONNREFUSED, WSAEHOSTDOWN, WSAEHOSTUNREACH:
      result := heConnection;

    ERROR_WINHTTP_NAME_NOT_RESOLVED, WSAHOST_NOT_FOUND, WSATRY_AGAIN, WSANO_DATA, WSANO_RECOVERY:
      result := heDns;

    ERROR_WINHTTP_OPERATION_CANCELLED, ERROR_OPERATION_ABORTED, ERROR_CANCELLED:
      result := heCancelled;

    ERROR_WINHTTP_SECURE_CERT_DATE_INVALID, ERROR_WINHTTP_SECURE_CERT_CN_INVALID,
      ERROR_WINHTTP_SECURE_INVALID_CA, ERROR_WINHTTP_SECURE_CERT_REV_FAILED,
      ERROR_WINHTTP_SECURE_INVALID_CERT, ERROR_WINHTTP_SECURE_CERT_REVOKED,
      ERROR_WINHTTP_SECURE_CERT_WRONG_USAGE, ERROR_WINHTTP_CLIENT_AUTH_CERT_NEEDED,
      ERROR_WINHTTP_CLIENT_CERT_NO_PRIVATE_KEY, ERROR_WINHTTP_CLIENT_CERT_NO_ACCESS_PRIVATE_KEY:
      result := heCertificate;

    ERROR_WINHTTP_SECURE_CHANNEL_ERROR, ERROR_WINHTTP_SECURE_FAILURE:
      result := heTls;

    ERROR_WINHTTP_INVALID_SERVER_RESPONSE, ERROR_WINHTTP_INVALID_HEADER,
      ERROR_WINHTTP_HEADER_SIZE_OVERFLOW, ERROR_WINHTTP_CHUNKED_ENCODING_HEADER_SIZE_OVERFLOW,
      ERROR_WINHTTP_RESPONSE_DRAIN_OVERFLOW:
      result := heInvalidResponse;
  end;

{$ENDIF}

end;

function transportFailure(
  const err: Exception;
  code: integer;
  const details: THttpRequestInfo;
  finishedAt: TDateTime
  ): IHttpResponse;
begin
  if err is EOSError then
    code := EOSError(err).errorCode
  else if (err is EHttpReplayBlocked) or (err is EAbort) then
    code := 0;

  result := THttpResponse.newFailure(details, finishedAt, classifyTransportError(err, code), code, err.className);
end;

function TNetHttpTransport.execute(
  const url: string;
  const headers: TNameValueArray;
  source: TStream;
  var details: THttpRequestInfo;
  const timer: TStopwatch;
  out finishedAt: TDateTime
  ): IHttpResponse;
var
  current, target, location: string;
  remaining: integer;
  outgoing: TNameValueArray;
begin
  current := url;
  remaining := fMaxRedirects;
  outgoing := headers;

  if (headerIndex(headers, 'Cookie') < 0) and (headerIndex(details.headers, 'Cookie') >= 0) then begin
    outgoing := copy(headers, 0, length(headers));
    TNetHttpHeaders.putHeader(outgoing, 'Cookie', details.headerValue('Cookie'));
  end;

  repeat
    result := executeOnce(current, outgoing, source, details, timer, finishedAt, location);

    if (remaining = 0) or (details.method <> 'GET') or assigned(source) then
      exit;

    case result.statusCode of
      301, 302, 303, 307, 308:
        target := TNetHttpUrl.redirectUrl(current, location);

      else
        exit;
    end;

    if (target = '') or (target = current) then
      exit;

    current := target;

    TNetHttpUrl.splitRequestUrl(current, details.url, details.queryString);

    outgoing := requestHeaders(current, headers);

    details.headers := copy(outgoing, 0, length(outgoing));

    inc(details.redirectCount);
    dec(remaining);
  until false;
end;

function TNetHttpTransport.executeOnce(
  const url: string;
  const headers: TNameValueArray;
  source: TStream;
  var details: THttpRequestInfo;
  const timer: TStopwatch;
  out finishedAt: TDateTime;
  out location: string
  ): IHttpResponse;
var
  request: System.Net.HttpClient.IHttpRequest;
  response: System.Net.HttpClient.IHttpResponse;
  responseStream: TMemoryStream;
  code: integer;
begin
  location := '';
  responseStream := nil;

  try
    try

{$IFDEF MSWINDOWS}

      setLastError(0);

{$ENDIF}

      request := fClient.getRequest(details.method, url);
      request.sourceStream := source;

      if details.bodyKind = hbMultipart then begin
        source.position := 0;
        request.addHeader('Content-Type', details.contentType);
      end;

      responseStream := TSingleRequestStream.Create;

{$IFDEF MSWINDOWS}

      setLastError(0);

{$ENDIF}

      response := fClient.execute(request, responseStream, headers);

      details.durationMs := timer.elapsedMilliseconds;
      finishedAt := now;

      if not assigned(response) or (response.statusCode < 100) or (response.statusCode > 599) then
        exit(THttpResponse.newFailure(details, finishedAt, heInvalidResponse, 0, ''));

      if fAllowCookies and assigned(response.cookies) then
        storeCookies(TURI.Create(url), response.cookies.toArray);

      if (fMaxRedirects > 0) and (response.statusCode div 100 = 3) then
        location := response.headerValue['Location'];

      result := THttpResponse.newResponse(response, details, finishedAt, responseStream);
    except
      on err: Exception do begin

{$IFDEF MSWINDOWS}

        code := getLastError;

{$ELSE}

        code := 0;

{$ENDIF}

        if not((err is ENetException) or (err is EOSError) or (err is EAbort)) then
          raise;

        details.durationMs := timer.elapsedMilliseconds;
        finishedAt := now;
        exit(transportFailure(err, code, details, finishedAt));
      end;
    end;
  finally
    response := nil;
    //newResponse clears the variable when it takes ownership.
    responseStream.free;
    request := nil;
  end;
end;

end.
