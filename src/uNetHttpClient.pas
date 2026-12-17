unit uNetHttpClient;

interface

uses
  System.Net.URLClient, //clear warning in THTTPClient.SetContentType
  System.NetConsts, //clear warning in THTTPClient.SetContentType
  System.Net.HttpClient,
  System.Net.Mime;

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

  THttpErrorType = (
    heNone, heTimeout, heConnection, heDns, heCertificate, heCancelled,
    heInvalidResponse, heTls, heUnknown
    );

  IHttpResponse = interface
    function requestInfo: string;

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
  end;

  THttpResponse = class(TInterfacedObject, IHttpResponse)
  private
    fRequestInfo: string;
    fErrorType: THttpErrorType;
    fErrorCode: integer;
    fErrorMessage: string;
    fExceptionClass: string;

    fResponse: System.Net.HttpClient.IHttpResponse;
  public
    constructor Create(response: System.Net.HttpClient.IHttpResponse; info: string);

    function requestInfo: string;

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
  end;

  IHttpClient = interface
    function setHeader(const key, value: string): IHttpClient;
    function removeHeader(const key: string): IHttpClient;

    function setCommonHeader(const key, value: string): IHttpClient;
    function removeCommonHeader(const key: string): IHttpClient;
    function clearCommonHeaders: IHttpClient;

    function basicAuthentication(username, password: string): IHttpClient;

    function delete(url: string): IHttpResponse;

    function get(url: string): IHttpResponse;

    function post(url, rawText: string): IHttpResponse; overload;
    function post(url: string; queryParams: IQueryParams): IHttpResponse; overload;
    function post(url: string; formData: IFormData): IHttpResponse; overload;

    function put(url, rawText: string): IHttpResponse; overload;
    function put(url, key, value: string): IHttpResponse; overload;
    function put(url: string; keyValuePairs: TArray<TKeyValuePair>): IHttpResponse; overload;

    function patch(url, rawText: string): IHttpResponse;

    function connectionTimeout(milliseconds: integer): IHttpClient;
    function responseTimeout(milliseconds: integer): IHttpClient;
  end;

  THttpRequest = class(TInterfacedObject, IHttpClient)
  private type
    TRequestKind = (rkGet, rkDelete, rkPostJson, rkPostForm, rkPostMultipart, rkPutJson, rkPutForm, rkPatch);
  private
    fRequest: THttpClient;

    fCommonHeaders: System.Net.URLClient.TNameValueArray;
    fHeaders: System.Net.URLClient.TNameValueArray;

    function executeRequest(
      kind: TRequestKind;
      const url: string;
      const rawText: string = '';
      const queryParams: IQueryParams = nil;
      const formData: IFormData = nil;
      const pairs: TArray<TKeyValuePair> = nil
      ): IHttpResponse;

    function buildHeaders(kind: TRequestKind): TNameValueArray;
    procedure clearHeaders;

    function generateRequestInfo(
      const method: string;
      const url: string;
      const contentAsString: string;
      const headers: TNameValueArray;
      queryParams: IQueryParams;
      formData: IFormData = nil
      ): string;
  public
    constructor Create;
    destructor Destroy; override;

    class function New: IHttpClient;

    function setHeader(const key, value: string): IHttpClient;
    function removeHeader(const key: string): IHttpClient;

    function setCommonHeader(const key, value: string): IHttpClient;
    function removeCommonHeader(const key: string): IHttpClient;
    function clearCommonHeaders: IHttpClient;

    function basicAuthentication(username, password: string): IHttpClient;

    function delete(url: string): IHttpResponse;

    function get(url: string): IHttpResponse;

    function post(url, rawText: string): IHttpResponse; overload;
    function post(url: string; queryParams: IQueryParams): IHttpResponse; overload;
    function post(url: string; formData: IFormData): IHttpResponse; overload;

    function put(url, rawText: string): IHttpResponse; overload;
    function put(url, key, value: string): IHttpResponse; overload;
    function put(url: string; keyValuePairs: TArray<TKeyValuePair>): IHttpResponse; overload;

    function patch(url, rawText: string): IHttpResponse;

    function connectionTimeout(milliseconds: integer): IHttpClient;
    function responseTimeout(milliseconds: integer): IHttpClient;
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
  System.Classes,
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

function THttpRequest.basicAuthentication(username, password: string): IHttpClient;
begin
  result := self.setHeader('Authorization', 'Basic ' + TNetEncoding.Base64.encode(username + ':' + password));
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
      rkPostJson, rkPutJson, rkPatch: putHeader(result, 'Content-Type', 'application/json');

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

function THttpRequest.generateRequestInfo(
  const method: string;
  const url: string;
  const contentAsString: string;
  const headers: TNameValueArray;
  queryParams: IQueryParams;
  formData: IFormData = nil
  ): string;
var
  rURI: TURI;
  pair: TNameValuePair;
  rField: TField;
begin
  rURI := TURI.Create(url);

  result := method + ' ' + rURI.Path + ' HTTP/1.1'
    + sLineBreak + 'Host: ' + rURI.host;

  if rURI.port <> 80 then
    result := result + ':' + rURI.port.toString;

  for pair in headers do
    result := result + sLineBreak + pair.name + ': ' + pair.value;

  if queryParams <> nil then begin
    result := result + sLineBreak + 'Query Params: ' + contentAsString;
  end
  else if formData <> nil then begin
    result := result
      + sLineBreak + 'Content-Type: ' + formData.getMultipartObj.MimeTypeHeader + sLineBreak + sLineBreak;

    if length(formData.fields) > 0 then
      result := result + '--' + formData.getMultipartObj.MimeTypeHeader.replace('multipart/form-data; boundary=', '');

    for rField in formData.fields do begin
      if rField.fieldType = 'file' then
        result := result + sLineBreak +
          'Content-Disposition: form-data; name="' + rField.key + '"; filename="' + extractFileName(rField.value) + '"'
        //+ sLineBreak + 'Content-Type: image/png'
          + sLineBreak + sLineBreak + '(data)'
      else
        result := result + sLineBreak
          + 'Content-Disposition: form-data; name="' + rField.key + '"' + sLineBreak
          + sLineBreak
          + rField.value;

      result := result + sLineBreak
        + '--' + formData.getMultipartObj.MimeTypeHeader.replace('multipart/form-data; boundary=', '');
    end;
  end;

  if not contentAsString.isEmpty then
    result := result + sLineBreak + sLineBreak + '(uncoded)' + sLineBreak + contentAsString;
end;

class function THttpRequest.New: IHttpClient;
begin
  result := THttpRequest.Create;
end;

function formContent(const pairs: TArray<TKeyValuePair>): string;
var
  rPair: TKeyValuePair;
begin
  result := '';

  for rPair in pairs do begin
    if not result.isEmpty then
      result := result + '&';

    result := result + rPair.key + '=' + rPair.value;
  end;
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

function transportFailure(const err: Exception; code: integer; const url: string): IHttpResponse;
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

  if err.message <> '' then
    message := message + ' - ' + err.message;

  failure := THttpResponse.Create(nil, 'Erro ao acessar [' + url + ']' + sLineBreak + message);
  result := failure;

  failure.fErrorType := category;
  failure.fErrorCode := code;
  failure.fErrorMessage := message;
  failure.fExceptionClass := err.className;
end;

function THttpRequest.executeRequest(
  kind: TRequestKind;
  const url: string;
  const rawText: string;
  const queryParams: IQueryParams;
  const formData: IFormData;
  const pairs: TArray<TKeyValuePair>
  ): IHttpResponse;
const
  methods: array [TRequestKind] of string = ('GET', 'DELETE', 'POST', 'POST', 'POST', 'PUT', 'PUT', 'PATCH');
var
  headers: TNameValueArray;
  stream: TStringStream;
  request: System.Net.HttpClient.IHttpRequest;
  multipart: TMultipartFormData;
  code: integer;
  response: System.Net.HttpClient.IHttpResponse;
  content, info: string;
begin
  stream := nil;

  try
    headers := buildHeaders(kind);

    case kind of
      rkPostForm: content := queryParams.getContent;

      rkPutForm: content := formContent(pairs);

      else content := rawText;
    end;

    if kind in [rkPostJson, rkPostForm, rkPutJson, rkPutForm, rkPatch] then
      stream := TStringStream.Create(content, TEncoding.UTF8);

    try

{$IFDEF MSWINDOWS}

      setLastError(0);

{$ENDIF}

      request := fRequest.getRequest(methods[kind], url);

      if kind = rkPostMultipart then begin
        multipart := formData.getMultipartObj;
        request.sourceStream := multipart.stream;
        request.sourceStream.position := 0;
        request.addHeader('Content-Type', multipart.MimeTypeHeader);
      end
      else
        request.sourceStream := stream;

{$IFDEF MSWINDOWS}

      setLastError(0);

{$ENDIF}

      response := fRequest.execute(request, nil, headers);
    except
      on err: Exception do begin

{$IFDEF MSWINDOWS}

        code := getLastError;

{$ELSE}

        code := 0;

{$ENDIF}

        if not((err is ENetException) or (err is EOSError) or (err is EAbort)) then
          raise;

        exit(transportFailure(err, code, url));
      end;
    end;

    try
      info := generateRequestInfo(methods[kind], url, content, headers, queryParams, formData);
    except
      on err: Exception do
        info := methods[kind] + ' - diagnostico indisponivel (' + err.className + ')';
    end;

    result := THttpResponse.Create(response, info);
  finally
    request := nil;
    clearHeaders;
    stream.free;
  end;
end;

function THttpRequest.get(url: string): IHttpResponse;
begin
  result := executeRequest(rkGet, url);
end;

function THttpRequest.delete(url: string): IHttpResponse;
begin
  result := executeRequest(rkDelete, url);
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

constructor THttpResponse.Create(response: System.Net.HttpClient.IHttpResponse; info: string);
begin
  fResponse := response;
  fRequestInfo := info;

  if not assigned(response) then begin
    fErrorType := heUnknown;
    fErrorMessage := info;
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

function THttpResponse.data: string;
begin
  if fResponse = nil then
    exit('');

  result := '';

  if fResponse.headerValue['Content-type'].contains('application/json') then
    result := fResponse.contentAsString;
end;

function THttpResponse.requestInfo: string;
begin
  result := fRequestInfo;
end;

procedure THttpResponse.saveFile(filePath: string);
begin
  if fResponse = nil then
    exit;

  if fResponse.ContentStream = nil then
    exit;

  TMemoryStream(fResponse.ContentStream).saveToFile(filePath);
end;

function THttpResponse.statusCode: integer;
begin
  if fResponse = nil then
    exit(0);

  result := fResponse.statusCode;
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
