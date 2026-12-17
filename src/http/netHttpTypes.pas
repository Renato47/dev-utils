unit netHttpTypes;

interface

uses
  System.Classes,
  System.Net.URLClient,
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

function headerIndex(const headers: TNameValueArray; const key: string): integer;

implementation

uses
  System.SysUtils;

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

end.
