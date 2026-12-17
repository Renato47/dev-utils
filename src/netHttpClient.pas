unit netHttpClient;

interface

uses
  System.Net.URLClient, //clear warning in THTTPClient.SetContentType
  System.NetConsts, //clear warning in THTTPClient.SetContentType
  System.Net.HttpClient,
  System.Net.Mime,
  System.Classes,
  netHttpTypes,
  netHttpParams,
  netHttpHeaders,
  netHttpUrl,
  netHttpResponse;

type
  TKeyValuePair = netHttpTypes.TKeyValuePair;
  IQueryParams = netHttpTypes.IQueryParams;
  TField = netHttpTypes.TField;
  IFormData = netHttpTypes.IFormData;
  THttpBodyKind = netHttpTypes.THttpBodyKind;
  THttpRequestInfo = netHttpTypes.THttpRequestInfo;
  THttpErrorType = netHttpTypes.THttpErrorType;
  THttpResponseInfo = netHttpTypes.THttpResponseInfo;
  THttpMonitorKind = netHttpTypes.THttpMonitorKind;
  THttpMonitorEvent = netHttpTypes.THttpMonitorEvent;
  THttpMonitorHandler = netHttpTypes.THttpMonitorHandler;
  IHttpResponse = netHttpTypes.IHttpResponse;
  IHttpClient = netHttpTypes.IHttpClient;

const
  hbNone = netHttpTypes.hbNone;
  hbText = netHttpTypes.hbText;
  hbForm = netHttpTypes.hbForm;
  hbMultipart = netHttpTypes.hbMultipart;
  hbBinary = netHttpTypes.hbBinary;

  heNone = netHttpTypes.heNone;
  heTimeout = netHttpTypes.heTimeout;
  heConnection = netHttpTypes.heConnection;
  heDns = netHttpTypes.heDns;
  heCertificate = netHttpTypes.heCertificate;
  heCancelled = netHttpTypes.heCancelled;
  heInvalidResponse = netHttpTypes.heInvalidResponse;
  heTls = netHttpTypes.heTls;
  heUnknown = netHttpTypes.heUnknown;

  hmStarted = netHttpTypes.hmStarted;
  hmCompleted = netHttpTypes.hmCompleted;
  hmHttpError = netHttpTypes.hmHttpError;
  hmTransportError = netHttpTypes.hmTransportError;
  hmException = netHttpTypes.hmException;

type
  TQueryParams = netHttpParams.TQueryParams;
  TFormData = netHttpParams.TFormData;

  THttpResponse = netHttpResponse.THttpResponse;

  THttpRequest = class(TInterfacedObject, IHttpClient)
  private type
    TRequestKind = (rkGet, rkDelete, rkDeleteJson, rkPostJson, rkPostForm, rkPostMultipart, rkPutJson,
      rkPutForm, rkPatch, rkPostStream, rkPutStream);
  private
    fMonitor: THttpMonitorHandler;
    fNotifying: boolean;

    fUrl: TNetHttpUrl;
    fRequest: THttpClient;

    fHeaders: TNetHttpHeaders;

    function sendFile(kind: TRequestKind; const url, filePath, contentType: string): IHttpResponse;

    function executeRequest(
      kind: TRequestKind;
      const url: string;
      const rawText: string = '';
      const queryParams: IQueryParams = nil;
      const formData: IFormData = nil;
      const pairs: TArray<TKeyValuePair> = nil;
      source: TStream = nil;
      const mediaType: string = ''
      ): IHttpResponse;
  public
    constructor Create;
    destructor Destroy; override;

    class function New: IHttpClient;

    function baseUrl(const value: string): IHttpClient;

    function setHeader(const key, value: string): IHttpClient;
    function removeHeader(const key: string): IHttpClient;

    function setCommonHeader(const key, value: string): IHttpClient;
    function removeCommonHeader(const key: string): IHttpClient;
    function clearCommonHeaders: IHttpClient;

    function basicAuthentication(const username, password: string; common: boolean): IHttpClient;
    function bearerAuthentication(const token: string; common: boolean = true): IHttpClient;
    function apiKey(const headerName, value: string; common: boolean = true): IHttpClient;

    function delete(url: string): IHttpResponse; overload;
    function delete(url, rawText: string): IHttpResponse; overload;

    function get(url: string): IHttpResponse; overload;
    function get(url: string; queryParams: IQueryParams): IHttpResponse; overload;

    function post(url, rawText: string): IHttpResponse; overload;
    function post(url: string; queryParams: IQueryParams): IHttpResponse; overload;
    function post(url: string; formData: IFormData): IHttpResponse; overload;

    function postStream(const url: string; source: TStream; const contentType: string = ''): IHttpResponse;
    function postFile(const url, filePath: string; const contentType: string = ''): IHttpResponse;

    function put(url, rawText: string): IHttpResponse; overload;
    function put(url, key, value: string): IHttpResponse; overload;
    function put(url: string; keyValuePairs: TArray<TKeyValuePair>): IHttpResponse; overload;

    function putStream(const url: string; source: TStream; const contentType: string = ''): IHttpResponse;
    function putFile(const url, filePath: string; const contentType: string = ''): IHttpResponse;

    function patch(url, rawText: string): IHttpResponse;

    function connectionTimeout(milliseconds: integer): IHttpClient;
    function responseTimeout(milliseconds: integer): IHttpClient;

    function onMonitor(const handler: THttpMonitorHandler): IHttpClient;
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

  System.SyncObjs,
  System.Diagnostics,
  System.StrUtils,
  System.SysUtils,
  System.TypInfo;

const
  defaultConnectionTimeout = 10000;
  defaultResponseTimeout = 30000;

function THttpRequest.setHeader(const key, value: string): IHttpClient;
begin
  fHeaders.setHeader(key, value);
  result := self;
end;

function THttpRequest.setCommonHeader(const key, value: string): IHttpClient;
begin
  fHeaders.setCommonHeader(key, value);
  result := self;
end;

function THttpRequest.removeHeader(const key: string): IHttpClient;
begin
  fHeaders.removeHeader(key);
  result := self;
end;

function THttpRequest.removeCommonHeader(const key: string): IHttpClient;
begin
  fHeaders.removeCommonHeader(key);
  result := self;
end;

function THttpRequest.clearCommonHeaders: IHttpClient;
begin
  fHeaders.clearCommonHeaders;
  result := self;
end;

function THttpRequest.basicAuthentication(const username, password: string; common: boolean): IHttpClient;
begin
  fHeaders.basicAuthentication(username, password, common);
  result := self;
end;

function THttpRequest.bearerAuthentication(const token: string; common: boolean): IHttpClient;
begin
  fHeaders.bearerAuthentication(token, common);
  result := self;
end;

function THttpRequest.apiKey(const headerName, value: string; common: boolean): IHttpClient;
begin
  fHeaders.apiKey(headerName, value, common);
  result := self;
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

function THttpRequest.connectionTimeout(milliseconds: integer): IHttpClient;
begin
  if milliseconds <= 0 then
    raise EArgumentOutOfRangeException.Create('O timeout de conexao deve ser positivo.');

{$IF CompilerVersion >= 34.0}

  fRequest.connectionTimeout := milliseconds;

{$ELSEIF Defined(MSWINDOWS)}

  setSessionTimeout(fRequest, WINHTTP_OPTION_CONNECT_TIMEOUT, milliseconds);

{$ELSE}

  raise ENotSupportedException.Create('Timeout de conexao indisponivel nesta RTL.');

{$IFEND}

  result := self;
end;

function THttpRequest.baseUrl(const value: string): IHttpClient;
var
  originChanged: boolean;
begin
  fUrl.setBaseUrl(value, originChanged);
  if originChanged then begin
    fHeaders.clearHeaders;
    fHeaders.clearCommonHeaders;
  end;

  fRequest.handleRedirects := not fUrl.hasBaseUrl;
  result := self;
end;

//Seattle can follow HTTP 308 despite HandleRedirects=False. The RTL resets
//the response stream before replaying the request, even for an empty body.
type
  TSingleRequestStream = class(TMemoryStream)
  protected
    procedure SetSize(const newSize: int64); override;
  end;

procedure TSingleRequestStream.SetSize(const newSize: int64);
begin
  if newSize = 0 then
    raise ENetHTTPRequestException.Create('Reenvio automatico bloqueado pela URL base');

  inherited SetSize(newSize);
end;

function THttpRequest.responseTimeout(milliseconds: integer): IHttpClient;
begin
  if milliseconds <= 0 then
    raise EArgumentOutOfRangeException.Create('O timeout de resposta deve ser positivo.');

{$IF CompilerVersion >= 34.0}

  fRequest.responseTimeout := milliseconds;

{$ELSEIF Defined(MSWINDOWS)}

  setSessionTimeout(fRequest, WINHTTP_OPTION_RECEIVE_TIMEOUT, milliseconds);

{$ELSE}

  raise ENotSupportedException.Create('Timeout de resposta indisponivel nesta RTL.');

{$IFEND}

  result := self;
end;

constructor THttpRequest.Create;
begin
  fRequest := THttpClient.Create;

  fRequest.AcceptCharSet := 'utf-8';

{$IF Defined(MSWINDOWS) or (CompilerVersion >= 34.0)}

  connectionTimeout(defaultConnectionTimeout);
  responseTimeout(defaultResponseTimeout);

{$ENDIF}

end;

destructor THttpRequest.Destroy;
begin
  fRequest.free;

  inherited;
end;

class function THttpRequest.New: IHttpClient;
begin
  result := THttpRequest.Create;
end;

function classifyTransportError(const err: Exception; code: integer): THttpErrorType;
begin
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
      ERROR_CONNECTION_REFUSED, ERROR_NETWORK_UNREACHABLE,
      ERROR_HOST_UNREACHABLE, WSAENETDOWN, WSAENETUNREACH,
      WSAENETRESET, WSAECONNABORTED, WSAECONNRESET,
      WSAECONNREFUSED, WSAEHOSTDOWN, WSAEHOSTUNREACH:
      result := heConnection;

    ERROR_WINHTTP_NAME_NOT_RESOLVED, WSAHOST_NOT_FOUND, WSATRY_AGAIN, WSANO_DATA:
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
    code := EOSError(err).errorCode;

  result := THttpResponse.newFailure(details, finishedAt, classifyTransportError(err, code), code, err.className);
end;

var
  nextHttpRequestId: integer;

function THttpRequest.onMonitor(const handler: THttpMonitorHandler): IHttpClient;
begin
  fMonitor := handler;
  result := self;
end;

function THttpRequest.executeRequest(
  kind: TRequestKind;
  const url: string;
  const rawText: string;
  const queryParams: IQueryParams;
  const formData: IFormData;
  const pairs: TArray<TKeyValuePair>;
  source: TStream;
  const mediaType: string
  ): IHttpResponse;
const
  methods: array [TRequestKind] of string = ('GET', 'DELETE', 'DELETE', 'POST', 'POST', 'POST', 'PUT', 'PUT', 'PATCH',
    'POST', 'PUT');
var
  headers: TNameValueArray;
  stream: TStringStream;
  originalPosition: int64;
  request: System.Net.HttpClient.IHttpRequest;
  multipart: TMultipartFormData;
  code: integer;
  response: System.Net.HttpClient.IHttpResponse;
  content, requestUrl: string;
  responseStream: TMemoryStream;
  details: THttpRequestInfo;
  timer: TStopwatch;
  finishedAt: TDateTime;

  handler: THttpMonitorHandler;
  requestId: integer;
  started: boolean;

  procedure notify(kind: THttpMonitorKind; const reply: IHttpResponse; failure: Exception = nil);
  var
    event: THttpMonitorEvent;
  begin
    try
      event := default (THttpMonitorEvent);
      event.requestId := requestId;
      event.kind := kind;

      event.request := details;
      event.request.headers := copy(details.headers, 0, length(details.headers));
      event.request.fields := copy(details.fields, 0, length(details.fields));

      if assigned(reply) then begin
        event.response.hasResponse := reply.hasResponse;
        event.response.statusCode := reply.statusCode;
        event.response.success := reply.success;
        event.response.httpError := kind = hmHttpError;
        event.response.hasError := reply.hasError;
        event.response.errorType := reply.errorType;
        event.response.errorCode := reply.errorCode;
        event.response.exceptionClass := reply.exceptionClass;
        event.response.contentLength := reply.contentLength;
        event.response.hasContent := reply.hasContent;
        event.response.isJson := reply.isJson;
        event.response.isText := reply.isText;

        if event.response.hasContent then begin
          if event.response.isText then
            event.response.bodyKind := hbText
          else
            event.response.bodyKind := hbBinary;
        end;

        event.response.declaredContentLength := -1;
        event.response.finishedAt := finishedAt;
        event.response.durationMs := details.durationMs;

        try
          event.response := reply.responseDetails;
        except
          //Keep metadata if the response body cannot be decoded.
          on Exception do;
        end;
      end
      else if assigned(failure) then begin
        event.response.hasError := true;
        event.response.errorType := heUnknown;
        event.response.exceptionClass := failure.className;
        event.response.durationMs := details.durationMs;
        event.response.finishedAt := now;
      end;

      fNotifying := true;
      try
        handler(event);
      finally
        fNotifying := false;
      end;
    except
      on Exception do;
    end;
  end;

  procedure captureRequest;
  var
    i: integer;
  begin
    details := default (THttpRequestInfo);
    details.method := methods[kind];
    TNetHttpUrl.splitRequestUrl(requestUrl, details.url, details.queryString);

    details.headers := copy(headers, 0, length(headers));
    details.body := content;

    if stream <> nil then begin
      details.contentLength := stream.size;

      if kind in [rkPostForm, rkPutForm] then
        details.bodyKind := hbForm
      else
        details.bodyKind := hbText;
    end
    else if source <> nil then begin
      details.bodyKind := hbBinary;
      details.contentLength := source.size;

      if source is TFileStream then
        details.fileName := extractFileName(TFileStream(source).fileName);
    end
    else if kind = rkPostMultipart then begin
      TNetHttpHeaders.putHeader(details.headers, 'Content-Type', multipart.MimeTypeHeader);

      details.bodyKind := hbMultipart;
      details.contentLength := multipart.stream.size;
      details.fields := formData.fields;
      details.fields := copy(details.fields, 0, length(details.fields));

      for i := 0 to high(details.fields) do
        if details.fields[i].fieldType = 'file' then
          details.fields[i].value := extractFileName(details.fields[i].value);
    end;

    details.contentType := details.headerValue('Content-Type');
  end;

  function performRequest: IHttpResponse;
  begin
    multipart := nil;
    responseStream := nil;
    stream := nil;
    originalPosition := -1;

    try
      case kind of
        rkDeleteJson, rkPostJson, rkPutJson, rkPatch:
          headers := fHeaders.build('application/json');

        rkPostForm, rkPutForm:
          headers := fHeaders.build('application/x-www-form-urlencoded');

        rkPostMultipart:
          headers := fHeaders.buildMultipart;

        rkPostStream, rkPutStream: begin
            if source = nil then
              raise EArgumentNilException.Create('source');

            headers := fHeaders.buildStream(mediaType);
          end;

        else headers := fHeaders.build;
      end;

      if kind in [rkPostStream, rkPutStream] then begin
        originalPosition := source.position;

        if originalPosition < 0 then
          raise EStreamError.Create('Stream sem suporte a posicionamento');

        source.position := 0;

        if (source.position <> 0) or (source.size < 0) then
          raise EStreamError.Create('Stream sem suporte a posicionamento');

{$IF Defined(MSWINDOWS) and (CompilerVersion < 34.0)}

        if source.size > high(cardinal) then
          raise EStreamError.Create('Arquivo excede o limite de envio do WinHTTP');

{$ENDIF}

      end;

      if kind = rkGet then
        requestUrl := fUrl.resolve(url, queryParams)
      else
        requestUrl := fUrl.resolve(url);

      case kind of
        rkPostForm: content := queryParams.getContent;

        rkPutForm: content := formContent(pairs);

        else content := rawText;
      end;

      if kind in [rkDeleteJson, rkPostJson, rkPostForm, rkPutJson, rkPutForm, rkPatch] then
        stream := TStringStream.Create(content, TEncoding.UTF8);

      if kind = rkPostMultipart then
        multipart := formData.getMultipartObj;

      captureRequest;
      details.startedAt := now;

      if assigned(handler) then begin
        started := true;
        notify(hmStarted, nil);
      end;

      timer := TStopwatch.StartNew;

      try

{$IFDEF MSWINDOWS}

        setLastError(0);

{$ENDIF}

        request := fRequest.getRequest(methods[kind], requestUrl);

        if kind = rkPostMultipart then begin
          request.sourceStream := multipart.stream;
          request.sourceStream.position := 0;
          request.addHeader('Content-Type', multipart.MimeTypeHeader);
        end
        else if source <> nil then
          request.sourceStream := source
        else
          request.sourceStream := stream;

{$IFDEF MSWINDOWS}

        setLastError(0);

{$ENDIF}

        if fUrl.hasBaseUrl then
          responseStream := TSingleRequestStream.Create;

        response := fRequest.execute(request, responseStream, headers);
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

      details.durationMs := timer.elapsedMilliseconds;
      finishedAt := now;

      result := THttpResponse.newResponse(response, details, finishedAt, responseStream);
    finally
      response := nil;
      responseStream.free;
      request := nil;
      fHeaders.clearHeaders;
      stream.free;

      if originalPosition >= 0 then
        source.position := originalPosition;
    end;
  end;

begin
  if fNotifying then
    raise EInvalidOpException.Create('Requisicao recursiva no monitor HTTP');

  handler := fMonitor;

  if not assigned(handler) then
    exit(performRequest);

  requestId := TInterlocked.Increment(nextHttpRequestId);
  started := false;

  try
    result := performRequest;
  except
    on err: Exception do begin
      if started then begin
        details.durationMs := timer.elapsedMilliseconds;
        notify(hmException, nil, err);
      end;

      raise;
    end;
  end;

  if result.hasError then
    notify(hmTransportError, result)
  else if (result.statusCode >= 400) and (result.statusCode < 600) then
    notify(hmHttpError, result)
  else
    notify(hmCompleted, result);
end;

function THttpRequest.get(url: string): IHttpResponse;
begin
  result := executeRequest(rkGet, url);
end;

function THttpRequest.get(url: string; queryParams: IQueryParams): IHttpResponse;
begin
  result := executeRequest(rkGet, url, '', queryParams);
end;

function THttpRequest.postStream(const url: string; source: TStream; const contentType: string): IHttpResponse;
begin
  result := executeRequest(rkPostStream, url, '', nil, nil, nil, source, contentType);
end;

function THttpRequest.putStream(const url: string; source: TStream; const contentType: string): IHttpResponse;
begin
  result := executeRequest(rkPutStream, url, '', nil, nil, nil, source, contentType);
end;

function THttpRequest.sendFile(kind: TRequestKind; const url, filePath, contentType: string): IHttpResponse;
var
  source: TFileStream;
begin
  try
    source := TFileStream.Create(filePath, fmOpenRead or fmShareDenyWrite);
  except
    fHeaders.clearHeaders;
    raise;
  end;

  try
    result := executeRequest(kind, url, '', nil, nil, nil, source, contentType);
  finally
    source.free;
  end;
end;

function THttpRequest.postFile(const url, filePath, contentType: string): IHttpResponse;
begin
  result := sendFile(rkPostStream, url, filePath, contentType);
end;

function THttpRequest.putFile(const url, filePath, contentType: string): IHttpResponse;
begin
  result := sendFile(rkPutStream, url, filePath, contentType);
end;

function THttpRequest.delete(url: string): IHttpResponse;
begin
  result := executeRequest(rkDelete, url);
end;

function THttpRequest.delete(url, rawText: string): IHttpResponse;
begin
  result := executeRequest(rkDeleteJson, url, rawText);
end;

function THttpRequest.patch(url, rawText: string): IHttpResponse;
begin
  result := executeRequest(rkPatch, url, rawText);
end;

function THttpRequest.post(url: string; queryParams: IQueryParams): IHttpResponse;
begin
  result := executeRequest(rkPostForm, url, '', queryParams);
end;

function THttpRequest.post(url: string; formData: IFormData): IHttpResponse;
begin
  result := executeRequest(rkPostMultipart, url, '', nil, formData);
end;

function THttpRequest.post(url, rawText: string): IHttpResponse;
begin
  result := executeRequest(rkPostJson, url, rawText);
end;

function THttpRequest.put(url, key, value: string): IHttpResponse;
var
  pairs: TArray<TKeyValuePair>;
begin
  setLength(pairs, 1);
  pairs[0].key := key;
  pairs[0].value := value;
  result := put(url, pairs);
end;

function THttpRequest.put(url: string; keyValuePairs: TArray<TKeyValuePair>): IHttpResponse;
begin
  result := executeRequest(rkPutForm, url, '', nil, nil, keyValuePairs);
end;

function THttpRequest.put(url, rawText: string): IHttpResponse;
begin
  result := executeRequest(rkPutJson, url, rawText);
end;

end.
