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
    fMonitor: TNetHttpMonitor;

    fUrl: TNetHttpUrl;
    fTransport: TNetHttpTransport;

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
  end;

  fTransport.setHandleRedirects(not fUrl.hasBaseUrl);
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

class function THttpRequest.New: IHttpClient;
begin
  result := THttpRequest.Create;
end;

function THttpRequest.onMonitor(const handler: THttpMonitorHandler): IHttpClient;
begin
  fMonitor.setHandler(handler);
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
  body: TStream;
  multipart: TMultipartFormData;
  content, requestUrl: string;
  details: THttpRequestInfo;
  timer: TStopwatch;
  finishedAt: TDateTime;

  monitorContext: THttpMonitorContext;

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

        rkPostStream, rkPutStream:
          begin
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

        fTransport.validateSource(source);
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

      fMonitor.notifyStarted(monitorContext, details);

      timer := TStopwatch.StartNew;

      if multipart <> nil then
        body := multipart.stream
      else if source <> nil then
        body := source
      else
        body := stream;

      result := fTransport.execute(requestUrl, headers, body, details, timer, finishedAt);
    finally
      fHeaders.clearHeaders;
      stream.free;

      if originalPosition >= 0 then
        source.position := originalPosition;
    end;
  end;

begin
  if not fMonitor.prepare(monitorContext) then
    exit(performRequest);

  try
    result := performRequest;
  except
    on err: Exception do begin
      if monitorContext.started then begin
        details.durationMs := timer.elapsedMilliseconds;
        fMonitor.notifyException(monitorContext, details, err);
      end;

      raise;
    end;
  end;

  fMonitor.notifyFinished(monitorContext, details, result, finishedAt);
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
