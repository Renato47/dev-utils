unit netHttpResponse;

interface

uses
  System.Classes,
  System.Net.HttpClient,
  netHttpTypes;

type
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

    class function newResponse(
      const response: System.Net.HttpClient.IHttpResponse;
      const details: THttpRequestInfo;
      finishedAt: TDateTime;
      var ownedStream: TMemoryStream
      ): IHttpResponse; static;

    class function newFailure(
      const details: THttpRequestInfo;
      finishedAt: TDateTime;
      category: THttpErrorType;
      code: integer;
      const exceptionName: string
      ): IHttpResponse; static;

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

implementation

uses
  System.SysUtils,
  System.Net.URLClient;

class function THttpResponse.newResponse(
  const response: System.Net.HttpClient.IHttpResponse;
  const details: THttpRequestInfo;
  finishedAt: TDateTime;
  var ownedStream: TMemoryStream
  ): IHttpResponse;
var
  wrapper: THttpResponse;
begin
  wrapper := THttpResponse.Create(response, '');
  result := wrapper;
  wrapper.fRequestDetails := details;
  wrapper.fResponseInfo.finishedAt := finishedAt;

  //Transfer only after initialization. Without an external stream the RTL owns the content.
  wrapper.fResponseStream := ownedStream;
  ownedStream := nil;
end;

class function THttpResponse.newFailure(
  const details: THttpRequestInfo;
  finishedAt: TDateTime;
  category: THttpErrorType;
  code: integer;
  const exceptionName: string
  ): IHttpResponse;
const
  descriptions: array [THttpErrorType] of string = (
    '', 'Tempo limite excedido', 'Falha de conexao', 'Falha de resolucao DNS',
    'Falha de certificado', 'Requisicao cancelada', 'Resposta HTTP invalida',
    'Falha de negociacao TLS', 'Erro de transporte nao identificado',
    'Reenvio automatico bloqueado pelo cliente'
    );
var
  failure: THttpResponse;
  message: string;
begin
  message := descriptions[category];

  if code <> 0 then
    message := message + ' (' + intToStr(code) + ')';

  failure := THttpResponse.Create(nil, message);
  result := failure;
  failure.fRequestDetails := details;
  failure.fResponseInfo.finishedAt := finishedAt;
  failure.fErrorType := category;
  failure.fErrorCode := code;
  failure.fErrorMessage := message;
  failure.fExceptionClass := exceptionName;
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

end.
