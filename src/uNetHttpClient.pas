unit uNetHttpClient;

interface

uses
  System.Net.URLClient, //clear warning in THTTPClient.SetContentType
  System.NetConsts, //clear warning in THTTPClient.SetContentType
  System.Net.HttpClient,
  System.Net.Mime,
  System.Classes;

type
  TKeyValuePair = record
    key: string;
    value: string;
  end;

  IQueryParams = interface
    function add(key, value: string): IQueryParams;
    function getContent: string;
  end;

  TQueryParams = class(TInterfacedObject, IQueryParams)
  private
    fKeyValuePairs: TArray<TKeyValuePair>;
  public
    class function New: IQueryParams;

    function add(key, value: string): IQueryParams;
    function getContent: string;
  end;

  TField = record
    key: string;
    value: string;
    fieldType: string;
  end;

  IFormData = interface
    function getMultipartObj: TMultipartFormData;
    function fields: TArray<TField>;

    function addField(const fieldName, value: string): IFormData;
    function addFile(const fieldName, filePath: string): IFormData;
  end;

  TFormData = class(TInterfacedObject, IFormData)
  private
    fFields: TArray<TField>;
    fMultipart: TMultipartFormData;
  public
    constructor Create;
    destructor Destroy; override;
    class function New: IFormData;

    function getMultipartObj: TMultipartFormData;
    function fields: TArray<TField>;

    function addField(const fieldName, value: string): IFormData;
    function addFile(const fieldName, filePath: string): IFormData;
  end;

  THttpBodyKind = (hbNone, hbText, hbForm, hbMultipart, hbBinary);

  THttpRequestInfo = record
    method: string;
    url: string;
    queryString: string;
    headers: TNameValueArray;
    contentType: string;
    contentLength: int64;
    bodyKind: THttpBodyKind;
    body: string;
    fields: TArray<TField>;
    fileName: string;
    startedAt: TDateTime;
    durationMs: int64;

    function headerValue(const name: string): string;
  end;

  THttpErrorType = (
    heNone, heTimeout, heConnection, heDns, heCertificate, heCancelled,
    heInvalidResponse, heTls, heUnknown
    );

  THttpResponseInfo = record
    hasResponse: boolean;
    statusCode: integer;
    statusText: string;
    protocolVersion: string;
    success: boolean;
    httpError: boolean;
    headers: TNameValueArray;
    cookies: TCookiesArray;
    contentType: string;
    charset: string;
    contentEncoding: string;
    contentLength: int64;
    declaredContentLength: int64;
    hasContent: boolean;
    isJson: boolean;
    isText: boolean;
    bodyKind: THttpBodyKind;
    body: string;
    finishedAt: TDateTime;
    durationMs: int64;

    hasError: boolean;
    errorType: THttpErrorType;
    errorCode: integer;
    errorMessage: string;
    exceptionClass: string;

    function headerValue(const name: string): string;
  end;

  THttpMonitorKind = (hmStarted, hmCompleted, hmHttpError, hmTransportError, hmException);

  THttpMonitorEvent = record
    requestId: integer;
    kind: THttpMonitorKind;
    request: THttpRequestInfo;
    response: THttpResponseInfo;
  end;

  THttpMonitorHandler = reference to procedure(const event: THttpMonitorEvent);

  IHttpResponse = interface
    function requestInfo: string;
    function requestDetails: THttpRequestInfo;
    function responseDetails: THttpResponseInfo;

    function statusCode: integer;
    function data: string;

    function success: boolean;
    procedure saveFile(filePath: string);

    function hasResponse: boolean;
    function hasError: boolean;
    function errorType: THttpErrorType;
    function errorCode: integer;
    function errorMessage: string;
    function exceptionClass: string;

    function contentType: string;
    function contentLength: int64;
    function hasContent: boolean;
    function isJson: boolean;
    function isText: boolean;

    procedure saveToStream(destination: TStream);
  end;

  THttpResponse = class(TInterfacedObject, IHttpResponse)
  private
    fRequestInfo: string;
    fRequestDetails: THttpRequestInfo;
    fResponseInfo: THttpResponseInfo;
    fData: string;
    fDataLoaded: boolean;
    fContentType: string;
    fErrorType: THttpErrorType;
    fErrorCode: integer;
    fErrorMessage: string;
    fExceptionClass: string;

    fResponse: System.Net.HttpClient.IHttpResponse;
    fResponseStream: TMemoryStream;
    function readText: string;
  public
    destructor Destroy; override;
    constructor Create(response: System.Net.HttpClient.IHttpResponse; info: string);

    function requestInfo: string;
    function requestDetails: THttpRequestInfo;
    function responseDetails: THttpResponseInfo;

    function statusCode: integer;
    function data: string;

    function success: boolean;
    procedure saveFile(filePath: string);

    function hasResponse: boolean;
    function hasError: boolean;
    function errorType: THttpErrorType;
    function errorCode: integer;
    function errorMessage: string;
    function exceptionClass: string;

    function contentType: string;
    function contentLength: int64;
    function hasContent: boolean;
    function isJson: boolean;
    function isText: boolean;

    procedure saveToStream(destination: TStream);
  end;

  IHttpClient = interface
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

  THttpRequest = class(TInterfacedObject, IHttpClient)
  private type
    TRequestKind = (rkGet, rkDelete, rkDeleteJson, rkPostJson, rkPostForm, rkPostMultipart, rkPutJson,
      rkPutForm, rkPatch, rkPostStream, rkPutStream);
  private
    fMonitor: THttpMonitorHandler;
    fNotifying: boolean;

    fBaseUrl: string;
    fRequest: THttpClient;

    fCommonHeaders: System.Net.URLClient.TNameValueArray;
    fHeaders: System.Net.URLClient.TNameValueArray;

    function resolveUrl(const url: string): string;

    function setCredential(const headerName, value: string; common: boolean): IHttpClient;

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

    function buildHeaders(kind: TRequestKind): TNameValueArray;
    procedure clearHeaders;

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
  System.NetEncoding,
  System.TypInfo;

const
  defaultConnectionTimeout = 10000;
  defaultResponseTimeout = 30000;

function headerIndex(const headers: TNameValueArray; const key: string): integer;
var
  n: integer;
begin
  for n := 0 to high(headers) do
    if sameText(headers[n].name, key) then
      exit(n);

  result := -1;
end;

function findHeaderValue(const headers: TNameValueArray; const name: string): string;
var
  index: integer;
begin
  index := headerIndex(headers, name);

  if index < 0 then
    exit('');

  result := headers[index].value;
end;

function THttpRequestInfo.headerValue(const name: string): string;
begin
  result := findHeaderValue(headers, name);
end;

function THttpResponseInfo.headerValue(const name: string): string;
begin
  result := findHeaderValue(headers, name);
end;

procedure putHeader(var headers: TNameValueArray; const key, value: string);
var
  index: integer;
begin
  index := headerIndex(headers, key);

  if index < 0 then begin
    index := length(headers);
    setLength(headers, index + 1);
  end;

  headers[index] := TNameValuePair.Create(key, value);
end;

procedure dropHeader(var headers: TNameValueArray; const key: string);
var
  index, n: integer;
begin
  index := headerIndex(headers, key);

  if index < 0 then
    exit;

  for n := index to high(headers) - 1 do
    headers[n] := headers[n + 1];

  setLength(headers, length(headers) - 1);
end;

function THttpRequest.setHeader(const key, value: string): IHttpClient;
begin
  putHeader(fHeaders, key, value);
  result := self;
end;

function THttpRequest.setCommonHeader(const key, value: string): IHttpClient;
begin
  putHeader(fCommonHeaders, key, value);
  result := self;
end;

function THttpRequest.removeHeader(const key: string): IHttpClient;
begin
  dropHeader(fHeaders, key);
  result := self;
end;

function THttpRequest.removeCommonHeader(const key: string): IHttpClient;
begin
  dropHeader(fCommonHeaders, key);
  result := self;
end;

function THttpRequest.clearCommonHeaders: IHttpClient;
begin
  fCommonHeaders := nil;
  result := self;
end;

function THttpRequest.setCredential(const headerName, value: string; common: boolean): IHttpClient;
begin
  if common then
    result := setCommonHeader(headerName, value)
  else
    result := setHeader(headerName, value);
end;

function THttpRequest.basicAuthentication(const username, password: string; common: boolean): IHttpClient;
var
  encoder: TBase64Encoding;
begin
  encoder := TBase64Encoding.Create(0);
  try
    result := setCredential('Authorization', 'Basic ' + encoder.encode(username + ':' + password), common);
  finally
    encoder.free;
  end;
end;

procedure validateCredential(const value: string);
var
  ch: char;
begin
  if value.trim.isEmpty then
    raise EArgumentException.Create('Credencial HTTP vazia.');

  for ch in value do
    if (ord(ch) < 32) or (ord(ch) = 127) then
      raise EArgumentException.Create('Caractere de controle na credencial HTTP.');
end;

function THttpRequest.bearerAuthentication(const token: string; common: boolean): IHttpClient;
begin
  validateCredential(token);
  result := setCredential('Authorization', 'Bearer ' + token.trim, common);
end;

function THttpRequest.apiKey(const headerName, value: string; common: boolean): IHttpClient;
var
  ch: char;
begin
  if headerName.isEmpty then
    raise EArgumentException.Create('Nome do header da chave de API vazio.');

  for ch in headerName do
    if not charInSet(ch, ['a' .. 'z', 'A' .. 'Z', '0' .. '9', '!', '#', #36, '%', '&', #39,
        '*', '+', '-', '.', '^', '_', #96, '|', '~'])
    then
      raise EArgumentException.Create('Nome do header da chave de API invalido.');

  validateCredential(value);

  result := setCredential(headerName, value, common);
end;

procedure THttpRequest.clearHeaders;
begin
  setLength(fHeaders, 0);
end;

function THttpRequest.buildHeaders(kind: TRequestKind): TNameValueArray;
var
  pair: TNameValuePair;
begin
  result := copy(fCommonHeaders, 0, length(fCommonHeaders));

  for pair in fHeaders do
    putHeader(result, pair.name, pair.value);

  if kind = rkPostMultipart then
    dropHeader(result, 'Content-Type')
  else if headerIndex(result, 'Content-Type') < 0 then
    case kind of
      rkDeleteJson, rkPostJson, rkPutJson, rkPatch: putHeader(result, 'Content-Type', 'application/json');

      rkPostForm, rkPutForm: putHeader(result, 'Content-Type', 'application/x-www-form-urlencoded');
    end;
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

function httpUri(const value: string): TURI;
var
  authority, port: string;
  i, portNumber: integer;
  digit: char;
begin
  if not(value.startsWith('http://', true) or value.startsWith('https://', true))
    or value.contains('\')
  then
    raise EArgumentException.Create('URL HTTP invalida');

  authority := copy(value, pos('://', value) + 3, maxInt);

  i := 1;
  while (i <= length(authority)) and not charInSet(authority[i], ['/', '?', '#']) do
    inc(i);

  setLength(authority, i - 1);

  if (authority = '') or authority.contains('@') or authority.contains('%') then
    raise EArgumentException.Create('Host HTTP invalido');

  i := authority.lastIndexOf(':');

  if i > authority.lastIndexOf(']') then begin
    port := authority.substring(i + 1);

    for digit in port do
      if not charInSet(digit, ['0' .. '9']) then
        raise EArgumentException.Create('Porta HTTP invalida');

    if (i = 0)
      or (port = '')
      or not tryStrToInt(port, portNumber)
      or (portNumber < 1)
      or (portNumber > 65535)
    then
      raise EArgumentException.Create('Porta HTTP invalida');
  end;

  result := TURI.Create(value);

  if result.host = '' then
    raise EArgumentException.Create('Host HTTP invalido');
end;

function sameOrigin(const a, b: TURI): boolean;
begin
  result := sameText(a.scheme, b.scheme) and sameText(a.host, b.host) and (a.port = b.port);
end;

procedure validateUrlCharacters(const value: string);
var
  c: char;
begin
  for c in value do
    if (c <= ' ') or (c = '\') or (c = #127) then
      raise EArgumentException.Create('Caractere invalido na URL');
end;

function THttpRequest.baseUrl(const value: string): IHttpClient;
var
  normalized: string;
  uri: TURI;
begin
  normalized := value.trim;

  if normalized <> '' then begin
    validateUrlCharacters(normalized);

    if normalized.contains('?') or normalized.contains('#') then
      raise EArgumentException.Create('URL base nao aceita parametros ou fragmentos');

    uri := httpUri(normalized);
    normalized := normalized.trimRight(['/']);
  end;

  if (fBaseUrl <> '') and ((normalized = '') or not sameOrigin(TURI.Create(fBaseUrl), uri)) then begin
    clearHeaders;
    clearCommonHeaders;
  end;

  fBaseUrl := normalized;
  fRequest.handleRedirects := fBaseUrl = '';
  result := self;
end;

function THttpRequest.resolveUrl(const url: string): string;
var
  i: integer;
begin
  if fBaseUrl = '' then
    exit(url);

  validateUrlCharacters(url);

  if url.startsWith('//') then
    raise EArgumentException.Create('URL sem protocolo nao permitida');

  for i := 1 to length(url) do
    case url[i] of
      '/', '?', '#': break;

      ':':
        begin
          if not sameOrigin(TURI.Create(fBaseUrl), httpUri(url)) then
            raise EArgumentException.Create('URL fora da origem configurada');

          exit(url);
        end;
    end;

  result := fBaseUrl;

  if (url <> '') and not charInSet(url[1], ['/', '?', '#']) then
    result := result + '/';

  result := result + url;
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

procedure appendFormComponent(builder: TStringBuilder; const value: string);
const
  hex = '0123456789ABCDEF';
var
  b: byte;
begin
  for b in TEncoding.UTF8.getBytes(value) do
    case b of
      ord('A') .. ord('Z'), ord('a') .. ord('z'), ord('0') .. ord('9'),
        ord('*'), ord('-'), ord('.'), ord('_'):
        builder.append(char(b));

      ord(' '):
        builder.append('+');

      else
        builder
          .append('%')
          .append(hex[(b shr 4) + 1])
          .append(hex[(b and $0F) + 1]);
    end;
end;

function formContent(const pairs: TArray<TKeyValuePair>): string;
var
  builder: TStringBuilder;
  pair: TKeyValuePair;
begin
  builder := TStringBuilder.Create;

  try
    for pair in pairs do begin
      if builder.length > 0 then
        builder.append('&');

      appendFormComponent(builder, pair.key);
      builder.append('=');
      appendFormComponent(builder, pair.value);
    end;

    result := builder.toString;
  finally
    builder.free;
  end;
end;

function appendQuery(const url: string; const params: IQueryParams): string;
var
  query, fragment: string;
  index: integer;
begin
  result := url;

  if not assigned(params) then
    exit;

  query := params.getContent;

  if query = '' then
    exit;

  query := query.replace('+', '%20').replace('*', '%2A').replace('%7E', '~');

  index := pos('#', url);
  if index > 0 then begin
    fragment := copy(url, index, maxInt);
    result := copy(url, 1, index - 1);
  end;

  index := pos('?', result);

  if index = 0 then
    result := result + '?'
  else if (index < length(result)) and not result.endsWith('&') then
    result := result + '&';

  result := result + query + fragment;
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
  const details: THttpRequestInfo
  ): IHttpResponse;
const
  descriptions: array [THttpErrorType] of string = (
    '', 'Tempo limite excedido', 'Falha de conexao', 'Falha de resolucao DNS',
    'Falha de certificado', 'Requisicao cancelada', 'Resposta HTTP invalida',
    'Falha de negociacao TLS', 'Erro de transporte nao identificado'
    );
var
  failure: THttpResponse;
  category: THttpErrorType;
  message: string;
begin
  if err is EOSError then
    code := EOSError(err).errorCode;

  category := classifyTransportError(err, code);
  message := descriptions[category];

  if code <> 0 then
    message := message + ' (' + intToStr(code) + ')';

  failure := THttpResponse.Create(nil, message);
  failure.fRequestDetails := details;
  result := failure;

  failure.fErrorType := category;
  failure.fErrorCode := code;
  failure.fErrorMessage := message;
  failure.fExceptionClass := err.className;
end;

var
  nextHttpRequestId: integer;

function THttpRequest.onMonitor(const handler: THttpMonitorHandler): IHttpClient;
begin
  fMonitor := handler;
  result := self;
end;

function monitorOrigin(const url: string): string;
var
  uri: TURI;
  ch: char;
begin
  result := '';

  try
    uri := TURI.Create(url);

    if (uri.host = '') or not(sameText(uri.scheme, 'http') or sameText(uri.scheme, 'https')) then
      exit;

    for ch in uri.host do
      if not charInSet(ch, ['a' .. 'z', 'A' .. 'Z', '0' .. '9', '.', '-', ':', '[', ']']) then
        exit;

    result := uri.scheme + '://' + uri.host;

    if ((uri.port <> 80) or not sameText(uri.scheme, 'http'))
      and ((uri.port <> 443) or not sameText(uri.scheme, 'https'))
    then
      result := result + ':' + intToStr(uri.port);
  except
    on Exception do
      result := '';
  end;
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
  content, resolvedUrl, requestUrl: string;
  responseStream: TSingleRequestStream;
  wrapper: THttpResponse;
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
    separator, i: integer;
  begin
    details := default (THttpRequestInfo);
    details.method := methods[kind];
    details.url := requestUrl;

    separator := pos('#', details.url);

    if separator > 0 then
      setLength(details.url, separator - 1);

    separator := pos('?', details.url);

    if separator > 0 then
      details.queryString := copy(details.url, separator + 1, maxInt);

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
      putHeader(details.headers, 'Content-Type', multipart.MimeTypeHeader);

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
      headers := buildHeaders(kind);

      if kind in [rkPostStream, rkPutStream] then begin
        if source = nil then
          raise EArgumentNilException.Create('source');

        if mediaType.contains(#13) or mediaType.contains(#10) then
          raise EArgumentException.Create('Content-Type invalido');

        if mediaType.trim <> '' then
          putHeader(headers, 'Content-Type', mediaType.trim)
        else if headerIndex(headers, 'Content-Type') < 0 then
          putHeader(headers, 'Content-Type', 'application/octet-stream');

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

      resolvedUrl := resolveUrl(url);
      requestUrl := resolvedUrl;

      if kind = rkGet then
        requestUrl := appendQuery(resolvedUrl, queryParams);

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

        if fBaseUrl <> '' then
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
          exit(transportFailure(err, code, details));
        end;
      end;

      details.durationMs := timer.elapsedMilliseconds;
      finishedAt := now;

      wrapper := THttpResponse.Create(response, '');
      result := wrapper;

      wrapper.fRequestDetails := details;
      wrapper.fResponseInfo.finishedAt := finishedAt;
      wrapper.fResponseStream := responseStream;

      responseStream := nil;
    finally
      response := nil;
      responseStream.free;
      request := nil;
      clearHeaders;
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
    clearHeaders;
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

destructor THttpResponse.Destroy;
begin
  fResponse := nil;
  fResponseStream.free;

  inherited;
end;

constructor THttpResponse.Create(response: System.Net.HttpClient.IHttpResponse; info: string);
begin
  fResponse := response;
  fRequestInfo := info;

  fResponseInfo.finishedAt := now;
  fResponseInfo.declaredContentLength := -1;

  if assigned(response) then begin
    fResponseInfo.statusCode := response.statusCode;
    try
      fResponseInfo.statusText := response.statusText;
    except
      on ENetException do
        fResponseInfo.statusText := '';
    end;

    try
      case response.version of
        THTTPProtocolVersion.HTTP_1_0: fResponseInfo.protocolVersion := 'HTTP/1.0';

        THTTPProtocolVersion.HTTP_1_1: fResponseInfo.protocolVersion := 'HTTP/1.1';

        THTTPProtocolVersion.HTTP_2_0: fResponseInfo.protocolVersion := 'HTTP/2.0';
      end;
    except
      on ENetException do
        fResponseInfo.protocolVersion := '';
    end;

    fResponseInfo.headers := response.headers;

    if assigned(response.cookies) then
      fResponseInfo.cookies := response.cookies.toArray;

    fResponseInfo.charset := response.contentCharSet.trim([' ', '"', #39]);
    fResponseInfo.contentEncoding := response.contentEncoding;
    fResponseInfo.declaredContentLength := strToInt64Def(fResponseInfo.headerValue('Content-Length'), -1);

    fContentType := response.headerValue['Content-Type'];

    if pos(';', fContentType) > 0 then
      fContentType := copy(fContentType, 1, pos(';', fContentType) - 1);

    fContentType := fContentType.trim.toLower;
  end
  else begin
    fErrorType := heUnknown;
    fErrorMessage := 'Falha de transporte';
  end;
end;

function THttpResponse.hasResponse: boolean;
begin
  result := assigned(fResponse);
end;

function THttpResponse.hasError: boolean;
begin
  result := fErrorType <> heNone;
end;

function THttpResponse.errorType: THttpErrorType;
begin
  result := fErrorType;
end;

function THttpResponse.errorCode: integer;
begin
  result := fErrorCode;
end;

function THttpResponse.errorMessage: string;
begin
  result := fErrorMessage;
end;

function THttpResponse.exceptionClass: string;
begin
  result := fExceptionClass;
end;

function THttpResponse.contentType: string;
begin
  result := fContentType;
end;

function THttpResponse.contentLength: int64;
begin
  if not hasResponse or not assigned(fResponse.contentStream) then
    exit(0);

  result := fResponse.contentStream.size;
end;

function THttpResponse.hasContent: boolean;
begin
  result := contentLength > 0;
end;

function THttpResponse.isJson: boolean;
begin
  result := (fContentType = 'application/json')
    or (fContentType = 'text/json')
    or fContentType.endsWith('+json');
end;

function readPrefix(stream: TStream; limit: integer): TBytes;
var
  position: int64;
begin
  position := stream.position;
  try
    stream.position := 0;

    if stream.size < limit then
      limit := stream.size;

    setLength(result, limit);

    if limit > 0 then
      stream.readBuffer(result[0], limit);
  finally
    stream.position := position;
  end;
end;

function looksLikeText(stream: TStream): boolean;
var
  sample: TBytes;
  encoding: TEncoding;
  b: byte;
begin
  sample := readPrefix(stream, 512);
  encoding := nil;

  if TEncoding.getBufferEncoding(sample, encoding, TEncoding.UTF8) > 0 then
    exit(true);

  for b in sample do
    if b in [0 .. 8, 11, 14 .. 31, 127] then
      exit(false);

  result := not TEncoding.ASCII.getString(sample).startsWith('%PDF-');
end;

function THttpResponse.isText: boolean;
begin
  if fContentType = '' then
    exit(hasContent and looksLikeText(fResponse.contentStream));

  result := isJson
    or fContentType.startsWith('text/')
    or fContentType.endsWith('+xml')
    or (fContentType = 'application/xml')
    or (fContentType = 'application/javascript')
    or (fContentType = 'application/x-www-form-urlencoded')
    or (fContentType = 'application/x-ndjson')
    or (fContentType = 'application/yaml')
    or (fContentType = 'application/x-yaml');
end;

function THttpResponse.readText: string;
var
  stream: TStream;
  position: int64;
  encoding, customEncoding: TEncoding;
  charset: string;
  bomSize: integer;
begin
  result := '';

  if not hasContent or not isText then
    exit;

  stream := fResponse.contentStream;
  position := stream.position;
  encoding := nil;
  customEncoding := nil;

  try
    bomSize := TEncoding.getBufferEncoding(readPrefix(stream, 3), encoding, TEncoding.UTF8);

    if bomSize = 0 then begin
      charset := fResponseInfo.charset;

      if (charset <> '') and not sameText(charset, 'utf-8') then begin
        try
          customEncoding := TEncoding.getEncoding(charset);
          encoding := customEncoding;
        except
          on EEncodingError do
            encoding := TEncoding.UTF8;
        end;
      end;
    end;

    result := fResponse.contentAsString(encoding);

    if (bomSize > 0) and (result <> '') and (result[1] = #$FEFF) then
      delete(result, 1, 1);
  finally
    customEncoding.free;
    stream.position := position;
  end;
end;

function THttpResponse.data: string;
begin
  if not fDataLoaded then begin
    fData := readText;
    fDataLoaded := true;
  end;

  result := fData;
end;

function THttpResponse.responseDetails: THttpResponseInfo;
begin
  result := fResponseInfo;
  result.durationMs := fRequestDetails.durationMs;
  result.hasError := hasError;
  result.errorType := errorType;
  result.errorCode := errorCode;
  result.errorMessage := errorMessage;
  result.exceptionClass := exceptionClass;
  result.hasResponse := hasResponse;

  if not result.hasResponse then
    exit;

  result.headers := copy(fResponseInfo.headers, 0, length(fResponseInfo.headers));
  result.cookies := copy(fResponseInfo.cookies, 0, length(fResponseInfo.cookies));
  result.success := success;
  result.httpError := (result.statusCode >= 400) and (result.statusCode < 600);
  result.contentType := contentType;
  result.contentLength := contentLength;
  result.hasContent := result.contentLength > 0;
  result.isJson := isJson;
  result.isText := isText;

  if result.hasContent then begin
    if result.isText then begin
      result.bodyKind := hbText;
      result.body := data;
    end
    else
      result.bodyKind := hbBinary;
  end;
end;

function THttpResponse.requestDetails: THttpRequestInfo;
begin
  result := fRequestDetails;
  result.headers := copy(fRequestDetails.headers, 0, length(fRequestDetails.headers));
  result.fields := copy(fRequestDetails.fields, 0, length(fRequestDetails.fields));
end;

function THttpResponse.requestInfo: string;
var
  details: THttpRequestInfo;
  pair: TNameValuePair;
  field: TField;
begin
  if fRequestDetails.method = '' then
    exit(fRequestInfo);

  details := requestDetails;
  result := details.method + ' ' + details.url;

  for pair in details.headers do
    result := result + sLineBreak + pair.name + ': ' + pair.value;

  if details.body <> '' then
    result := result + sLineBreak + sLineBreak + details.body;

  for field in details.fields do
    result := result + sLineBreak + field.key + ': ' + field.value;

  if hasError then
    result := result + sLineBreak + errorMessage;
end;

procedure THttpResponse.saveToStream(destination: TStream);
var
  source: TStream;
  originalPosition: int64;
begin
  if destination = nil then
    raise EArgumentNilException.Create('destination');

  if not hasResponse then
    exit;

  source := fResponse.contentStream;

  if source = nil then
    exit;

  if source = destination then
    raise EArgumentException.Create('Origem e destino devem ser diferentes');

  originalPosition := source.position;
  try
    destination.copyFrom(source, 0);
  finally
    source.position := originalPosition;
  end;
end;

procedure THttpResponse.saveFile(filePath: string);
var
  destination: TFileStream;
begin
  if not hasResponse or (fResponse.contentStream = nil) then
    exit;

  destination := TFileStream.Create(filePath, fmCreate);
  try
    saveToStream(destination);
  finally
    destination.free;
  end;
end;

function THttpResponse.statusCode: integer;
begin
  result := fResponseInfo.statusCode;
end;

function THttpResponse.success: boolean;
begin
  result := (statusCode >= 200) and (statusCode < 300);
end;

function TFormData.addField(const fieldName, value: string): IFormData;
begin
  result := self;

  fMultipart.addField(fieldName, value);

  setLength(fFields, length(fFields) + 1);
  fields[high(fFields)].key := fieldName;
  fields[high(fFields)].value := value;
  fields[high(fFields)].fieldType := 'text';
end;

function TFormData.addFile(const fieldName, filePath: string): IFormData;
begin
  result := self;

  fMultipart.addFile(fieldName, filePath);

  setLength(fFields, length(fFields) + 1);
  fields[high(fFields)].key := fieldName;
  fields[high(fFields)].value := filePath;
  fields[high(fFields)].fieldType := 'file';
end;

constructor TFormData.Create;
begin
  fMultipart := TMultipartFormData.Create;
end;

destructor TFormData.Destroy;
begin
  fMultipart.free;

  inherited;
end;

function TFormData.fields: TArray<TField>;
begin
  result := fFields;
end;

function TFormData.getMultipartObj: TMultipartFormData;
begin
  result := fMultipart;
end;

class function TFormData.New: IFormData;
begin
  result := TFormData.Create;
end;

function TQueryParams.add(key, value: string): IQueryParams;
begin
  result := self;

  setLength(fKeyValuePairs, length(fKeyValuePairs) + 1);

  fKeyValuePairs[high(fKeyValuePairs)].key := key;
  fKeyValuePairs[high(fKeyValuePairs)].value := value;
end;

function TQueryParams.getContent: string;
begin
  result := formContent(fKeyValuePairs);
end;

class function TQueryParams.New: IQueryParams;
begin
  result := TQueryParams.Create;
end;

end.
