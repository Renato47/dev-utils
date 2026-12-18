unit netHttpClient;

interface

uses
  System.Net.URLClient,
  System.Net.Mime,
  System.Classes,
  netHttpTypes,
  netHttpParams,
  netHttpHeaders,
  netHttpUrl,
  netHttpResponse,
  netHttpMonitor,
  netHttpTransport;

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
  heReplayBlocked = netHttpTypes.heReplayBlocked;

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

    TRequestOptions = record
      kind: TRequestKind;
      url: string;
      rawText: string;
      queryParams: IQueryParams;
      formData: IFormData;
      pairs: TArray<TKeyValuePair>;
      source: TStream;
      mediaType: string;

      class function new(kind: TRequestKind; const url: string; const rawText: string = ''): TRequestOptions; static;
    end;

    TPreparedRequest = record
      url: string;
      headers: TNameValueArray;
      details: THttpRequestInfo;
      body: TStream;
      ownedBody: TStringStream;
      originalPosition: int64;
    end;
  private
    fMonitor: TNetHttpMonitor;
    fUrl: TNetHttpUrl;
    fTransport: TNetHttpTransport;
    fHeaders: TNetHttpHeaders;

    procedure prepareText(var request: TPreparedRequest; const content: string; bodyKind: THttpBodyKind);
    procedure prepareStream(var request: TPreparedRequest; source: TStream; const mediaType: string);
    procedure prepareMultipart(var request: TPreparedRequest; const formData: IFormData);
    procedure prepareRequest(const options: TRequestOptions; var request: TPreparedRequest);

    procedure finishRequest(var request: TPreparedRequest);

    function executeRequest(const options: TRequestOptions): IHttpResponse;

    function sendStream(
      kind: TRequestKind;
      const url: string;
      source: TStream;
      const mediaType: string
      ): IHttpResponse;

    function sendFile(kind: TRequestKind; const url, filePath, contentType: string): IHttpResponse;
  public
    constructor Create;
    destructor Destroy; override;

    class function new: IHttpClient;

    function baseUrl(const value: string): IHttpClient;

    function setHeader(const key, value: string): IHttpClient;
    function removeHeader(const key: string): IHttpClient;

    function setCommonHeader(const key, value: string): IHttpClient;
    function removeCommonHeader(const key: string): IHttpClient;
    function clearCommonHeaders: IHttpClient;

    function basicAuthentication(const username, password: string; common: boolean): IHttpClient;
    function bearerAuthentication(const token: string; common: boolean = true): IHttpClient;
    function jwtAuthentication(const token: string; common: boolean = true): IHttpClient;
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

    function allowCookies(enabled: boolean): IHttpClient;
    function clearCookies: IHttpClient;
    function handleRedirects(enabled: boolean; maxRedirects: integer = 5): IHttpClient;

    function connectionTimeout(milliseconds: integer): IHttpClient;
    function responseTimeout(milliseconds: integer): IHttpClient;

    function onMonitor(const handler: THttpMonitorHandler): IHttpClient;
  end;

implementation

uses
  System.Diagnostics,
  System.SysUtils;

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

function THttpRequest.allowCookies(enabled: boolean): IHttpClient;
begin
  fTransport.allowCookies(enabled);
  result := self;
end;

function THttpRequest.clearCookies: IHttpClient;
begin
  fTransport.clearCookies;
  result := self;
end;

function THttpRequest.handleRedirects(enabled: boolean; maxRedirects: integer): IHttpClient;
begin
  fTransport.setHandleRedirects(enabled, maxRedirects);
  result := self;
end;

function THttpRequest.jwtAuthentication(const token: string; common: boolean): IHttpClient;
begin
  fHeaders.jwtAuthentication(token, common);
  result := self;
end;

function THttpRequest.connectionTimeout(milliseconds: integer): IHttpClient;
begin
  fTransport.connectionTimeout(milliseconds);
  result := self;
end;

function THttpRequest.responseTimeout(milliseconds: integer): IHttpClient;
begin
  fTransport.responseTimeout(milliseconds);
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
    fTransport.clearCookies;
  end;

  result := self;
end;

constructor THttpRequest.Create;
begin
  inherited Create;
  fTransport := TNetHttpTransport.Create;
end;

destructor THttpRequest.Destroy;
begin
  fTransport.free;
  inherited;
end;

class function THttpRequest.new: IHttpClient;
begin
  result := THttpRequest.Create;
end;

function THttpRequest.onMonitor(const handler: THttpMonitorHandler): IHttpClient;
begin
  fMonitor.setHandler(handler);
  result := self;
end;

class function THttpRequest.TRequestOptions.new(kind: TRequestKind; const url, rawText: string): TRequestOptions;
begin
  result := default (TRequestOptions);
  result.kind := kind;
  result.url := url;
  result.rawText := rawText;
end;

procedure THttpRequest.prepareText(var request: TPreparedRequest; const content: string; bodyKind: THttpBodyKind);
begin
  if bodyKind = hbForm then
    request.headers := fHeaders.build('application/x-www-form-urlencoded')
  else
    request.headers := fHeaders.build('application/json');

  request.ownedBody := TStringStream.Create(content, TEncoding.UTF8);
  request.body := request.ownedBody;
  request.details.body := content;
  request.details.bodyKind := bodyKind;
end;

procedure THttpRequest.prepareStream(var request: TPreparedRequest; source: TStream; const mediaType: string);
begin
  if source = nil then
    raise EArgumentNilException.Create('source');

  request.headers := fHeaders.buildStream(mediaType);
  request.body := source;
  request.originalPosition := source.position;

  if request.originalPosition < 0 then
    raise EStreamError.Create('Stream sem suporte a posicionamento');

  source.position := 0;
  fTransport.validateSource(source);

  request.details.bodyKind := hbBinary;

  if source is TFileStream then
    request.details.fileName := extractFileName(TFileStream(source).fileName);
end;

procedure THttpRequest.prepareMultipart(var request: TPreparedRequest; const formData: IFormData);
var
  multipart: TMultipartFormData;
  i: integer;
begin
  if not assigned(formData) then
    raise EArgumentNilException.Create('formData');

  request.headers := fHeaders.buildMultipart;

  multipart := formData.getMultipartObj;

  if not assigned(multipart) then
    raise EArgumentNilException.Create('multipart');

  request.body := multipart.stream;
  request.details.bodyKind := hbMultipart;
  request.details.contentType := multipart.mimeTypeHeader;
  request.details.fields := formData.fields;
  request.details.fields := copy(request.details.fields, 0, length(request.details.fields));

  for i := 0 to high(request.details.fields) do
    if request.details.fields[i].fieldType = 'file' then
      request.details.fields[i].value := extractFileName(request.details.fields[i].value);
end;

procedure THttpRequest.prepareRequest(const options: TRequestOptions; var request: TPreparedRequest);
const
  methods: array [TRequestKind] of string = ('GET', 'DELETE', 'DELETE', 'POST', 'POST', 'POST', 'PUT', 'PUT', 'PATCH',
    'POST', 'PUT');
begin
  if options.kind in [rkPostStream, rkPutStream] then
    prepareStream(request, options.source, options.mediaType);

  if options.kind = rkGet then
    request.url := fUrl.resolve(options.url, options.queryParams)
  else
    request.url := fUrl.resolve(options.url);

  case options.kind of
    rkDeleteJson, rkPostJson, rkPutJson, rkPatch:
      prepareText(request, options.rawText, hbText);

    rkPostForm:
      begin
        if not assigned(options.queryParams) then
          raise EArgumentNilException.Create('queryParams');

        prepareText(request, options.queryParams.getContent, hbForm);
      end;

    rkPutForm:
      prepareText(request, formContent(options.pairs), hbForm);

    rkPostMultipart:
      prepareMultipart(request, options.formData);

    rkGet, rkDelete:
      request.headers := fHeaders.build;
  end;

  request.details.method := methods[options.kind];
  TNetHttpUrl.splitRequestUrl(request.url, request.details.url, request.details.queryString);

  request.details.headers := fTransport.requestHeaders(
    request.url,
    copy(request.headers, 0, length(request.headers))
    );

  if options.kind = rkPostMultipart then
    TNetHttpHeaders.putHeader(request.details.headers, 'Content-Type', request.details.contentType)
  else
    request.details.contentType := request.details.headerValue('Content-Type');

  if assigned(request.body) then
    request.details.contentLength := request.body.size;
end;

procedure THttpRequest.finishRequest(var request: TPreparedRequest);
begin
  fHeaders.clearHeaders;
  request.ownedBody.free;

  if request.originalPosition >= 0 then
    request.body.position := request.originalPosition;
end;

function THttpRequest.executeRequest(const options: TRequestOptions): IHttpResponse;
var
  request: TPreparedRequest;
  monitor: THttpMonitorContext;
  reply: IHttpResponse;
  timer: TStopwatch;
  finishedAt: TDateTime;
begin
  fMonitor.prepare(monitor);
  request := default (TPreparedRequest);
  request.originalPosition := -1;
  try
    try
      prepareRequest(options, request);
      request.details.startedAt := now;
      fMonitor.notifyStarted(monitor, request.details);
      timer := TStopwatch.StartNew;
      reply := fTransport.execute(request.url, request.headers, request.body, request.details, timer, finishedAt);
    finally
      finishRequest(request);
    end;
  except
    on err: Exception do begin
      if monitor.started then begin
        request.details.durationMs := timer.elapsedMilliseconds;
        fMonitor.notifyException(monitor, request.details, err, reply);
      end;

      raise;
    end;
  end;

  result := reply;

  if monitor.started then
    fMonitor.notifyFinished(monitor, request.details, result, finishedAt);
end;

function THttpRequest.sendStream(
  kind: TRequestKind;
  const url: string;
  source: TStream;
  const mediaType: string
  ): IHttpResponse;
var
  options: TRequestOptions;
begin
  options := TRequestOptions.new(kind, url);
  options.source := source;
  options.mediaType := mediaType;
  result := executeRequest(options);
end;

function THttpRequest.get(url: string): IHttpResponse;
begin
  result := executeRequest(TRequestOptions.new(rkGet, url));
end;

function THttpRequest.get(url: string; queryParams: IQueryParams): IHttpResponse;
var
  options: TRequestOptions;
begin
  options := TRequestOptions.new(rkGet, url);
  options.queryParams := queryParams;
  result := executeRequest(options);
end;

function THttpRequest.postStream(const url: string; source: TStream; const contentType: string): IHttpResponse;
begin
  result := sendStream(rkPostStream, url, source, contentType);
end;

function THttpRequest.putStream(const url: string; source: TStream; const contentType: string): IHttpResponse;
begin
  result := sendStream(rkPutStream, url, source, contentType);
end;

function THttpRequest.sendFile(kind: TRequestKind; const url, filePath, contentType: string): IHttpResponse;
var
  source: TFileStream;
begin
  try
    validateFilePath(filePath);
    source := TFileStream.Create(filePath, fmOpenRead or fmShareDenyWrite);
  except
    fHeaders.clearHeaders;
    raise;
  end;

  try
    result := sendStream(kind, url, source, contentType);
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
  result := executeRequest(TRequestOptions.new(rkDelete, url));
end;

function THttpRequest.delete(url, rawText: string): IHttpResponse;
begin
  result := executeRequest(TRequestOptions.new(rkDeleteJson, url, rawText));
end;

function THttpRequest.patch(url, rawText: string): IHttpResponse;
begin
  result := executeRequest(TRequestOptions.new(rkPatch, url, rawText));
end;

function THttpRequest.post(url: string; queryParams: IQueryParams): IHttpResponse;
var
  options: TRequestOptions;
begin
  options := TRequestOptions.new(rkPostForm, url);
  options.queryParams := queryParams;
  result := executeRequest(options);
end;

function THttpRequest.post(url: string; formData: IFormData): IHttpResponse;
var
  options: TRequestOptions;
begin
  options := TRequestOptions.new(rkPostMultipart, url);
  options.formData := formData;
  result := executeRequest(options);
end;

function THttpRequest.post(url, rawText: string): IHttpResponse;
begin
  result := executeRequest(TRequestOptions.new(rkPostJson, url, rawText));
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
var
  options: TRequestOptions;
begin
  options := TRequestOptions.new(rkPutForm, url);
  options.pairs := keyValuePairs;
  result := executeRequest(options);
end;

function THttpRequest.put(url, rawText: string): IHttpResponse;
begin
  result := executeRequest(TRequestOptions.new(rkPutJson, url, rawText));
end;

end.
