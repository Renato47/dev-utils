unit netHttpMonitor;

interface

uses
  System.SysUtils,
  netHttpTypes;

type
  THttpMonitorContext = record
  private
    fHandler: THttpMonitorHandler;
    fRequestId: integer;
    fStarted: boolean;
  public
    property started: boolean read fStarted;
  end;

  TNetHttpMonitor = record
  private
    fHandler: THttpMonitorHandler;
    fNotifying: boolean;

    procedure notify(
      const context: THttpMonitorContext;
      kind: THttpMonitorKind;
      const details: THttpRequestInfo;
      const reply: IHttpResponse;
      finishedAt: TDateTime;
      failure: Exception = nil
      );
  public
    procedure setHandler(const handler: THttpMonitorHandler);
    function prepare(out context: THttpMonitorContext): boolean;
    procedure notifyStarted(var context: THttpMonitorContext; const details: THttpRequestInfo);

    procedure notifyFinished(
      const context: THttpMonitorContext;
      const details: THttpRequestInfo;
      const reply: IHttpResponse;
      finishedAt: TDateTime
      );

    procedure notifyException(
      const context: THttpMonitorContext;
      const details: THttpRequestInfo;
      failure: Exception;
      const reply: IHttpResponse = nil
      );
  end;

implementation

uses
  System.SyncObjs;

var
  nextHttpRequestId: integer;

procedure TNetHttpMonitor.setHandler(const handler: THttpMonitorHandler);
begin
  fHandler := handler;
end;

function TNetHttpMonitor.prepare(out context: THttpMonitorContext): boolean;
begin
  if fNotifying then
    raise EInvalidOpException.Create('Requisicao recursiva no monitor HTTP');

  context := default (THttpMonitorContext);
  context.fHandler := fHandler;
  result := assigned(context.fHandler);

  if result then
    context.fRequestId := TInterlocked.increment(nextHttpRequestId);
end;

procedure TNetHttpMonitor.notifyStarted(var context: THttpMonitorContext; const details: THttpRequestInfo);
begin
  if not assigned(context.fHandler) then
    exit;

  context.fStarted := true;
  notify(context, hmStarted, details, nil, 0);
end;

procedure TNetHttpMonitor.notifyFinished(
  const context: THttpMonitorContext;
  const details: THttpRequestInfo;
  const reply: IHttpResponse;
  finishedAt: TDateTime
  );
var
  kind: THttpMonitorKind;
begin
  if reply.hasError then
    kind := hmTransportError
  else if (reply.statusCode >= 400) and (reply.statusCode < 600) then
    kind := hmHttpError
  else
    kind := hmCompleted;

  notify(context, kind, details, reply, finishedAt);
end;

procedure TNetHttpMonitor.notifyException(
  const context: THttpMonitorContext;
  const details: THttpRequestInfo;
  failure: Exception;
  const reply: IHttpResponse
  );
begin
  notify(context, hmException, details, reply, now, failure);
end;

function monitorResponse(const reply: IHttpResponse; finishedAt: TDateTime; durationMs: int64): THttpResponseInfo;
begin
  try
    result := reply.responseDetails;
  except
    //Keep the available metadata when decoding the response body fails.
    on Exception do begin
      result := default (THttpResponseInfo);
      result.hasResponse := reply.hasResponse;
      result.statusCode := reply.statusCode;
      result.success := reply.success;
      result.httpError := (result.statusCode >= 400) and (result.statusCode < 600);
      result.hasError := reply.hasError;
      result.errorType := reply.errorType;
      result.errorCode := reply.errorCode;
      result.errorMessage := reply.errorMessage;
      result.exceptionClass := reply.exceptionClass;
      result.contentLength := reply.contentLength;
      result.hasContent := reply.hasContent;
      result.isJson := reply.isJson;
      result.isText := reply.isText;

      if result.hasContent then begin
        if result.isText then
          result.bodyKind := hbText
        else
          result.bodyKind := hbBinary;
      end;

      result.declaredContentLength := -1;
      result.finishedAt := finishedAt;
      result.durationMs := durationMs;
    end;
  end;
end;

procedure TNetHttpMonitor.notify(
  const context: THttpMonitorContext;
  kind: THttpMonitorKind;
  const details: THttpRequestInfo;
  const reply: IHttpResponse;
  finishedAt: TDateTime;
  failure: Exception
  );
var
  event: THttpMonitorEvent;
begin
  try
    event := default (THttpMonitorEvent);
    event.requestId := context.fRequestId;
    event.kind := kind;
    event.request := details;
    event.request.headers := copy(details.headers, 0, length(details.headers));
    event.request.fields := copy(details.fields, 0, length(details.fields));

    if assigned(reply) then
      event.response := monitorResponse(reply, finishedAt, details.durationMs);

    if assigned(failure) then begin
      event.localExceptionClass := failure.className;
      event.localErrorMessage := 'Falha local ao executar ou finalizar a requisicao HTTP';

      if not event.response.hasError then begin
        event.response.success := false;
        event.response.hasError := true;
        event.response.errorType := heUnknown;
        event.response.exceptionClass := event.localExceptionClass;
        event.response.errorMessage := event.localErrorMessage;
      end;

      if not assigned(reply) then begin
        event.response.declaredContentLength := -1;
        event.response.finishedAt := finishedAt;
      end;

      event.response.durationMs := details.durationMs;
    end;

    fNotifying := true;
    try
      context.fHandler(event);
    finally
      fNotifying := false;
    end;
  except
    //Monitoring must not replace the HTTP result or the original exception.
    on Exception do;
  end;
end;

end.
