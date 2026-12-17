unit netHttpClient.test;

interface

procedure testNetHttpClient;

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, System.SyncObjs,
  IdHTTPServer, IdCustomHTTPServer, IdContext, netHttpUrl, netHttpClient;

type
  //Simulates a caller-owned stream failing while its original position is restored.
  TFailingStream = class(TMemoryStream)
    failRestore: boolean;
    function Seek(const offset: int64; origin: TSeekOrigin): int64; override;
  end;

  TLocalApi = class
  private
    fServer: TIdHTTPServer;
    fHits: integer;
    procedure acceptAuth(context: TIdContext; const scheme, data: string;
      var user, password: string; var handled: boolean);
    procedure handle(context: TIdContext; req: TIdHTTPRequestInfo; res: TIdHTTPResponseInfo);
  public
    constructor Create;
    destructor Destroy; override;
    function url: string;
    function hits: integer;
  end;

function TFailingStream.Seek(const offset: int64; origin: TSeekOrigin): int64;
begin
  if failRestore and (origin = soBeginning) and (offset = 13) then
    raise EStreamError.Create('falha intencional ao restaurar o stream');
  result := inherited Seek(offset, origin);
end;

constructor TLocalApi.Create;
begin
  inherited Create;
  fServer := TIdHTTPServer.Create(nil);
  with fServer.bindings.add do begin
    ip := '127.0.0.1';
    port := 0;
  end;
  fServer.onParseAuthentication := acceptAuth;
  fServer.parseParams := false;
  fServer.onCommandGet := handle;
  fServer.onCommandOther := handle;
  fServer.active := true;
end;

destructor TLocalApi.Destroy;
begin
  fServer.free;
  inherited;
end;

function TLocalApi.url: string;
begin
  result := 'http://127.0.0.1:' + intToStr(fServer.bindings[0].port);
end;

function TLocalApi.hits: integer;
begin
  result := TInterlocked.CompareExchange(fHits, 0, 0);
end;

procedure TLocalApi.acceptAuth(context: TIdContext; const scheme, data: string;
  var user, password: string; var handled: boolean);
begin
  //Accept arbitrary schemes so the tests can inspect the raw header.
  handled := true;
end;

procedure TLocalApi.handle(context: TIdContext; req: TIdHTTPRequestInfo; res: TIdHTTPResponseInfo);
begin
  TInterlocked.Increment(fHits);
  res.contentType := 'text/plain';
  res.charSet := 'utf-8';
  res.customHeaders.values['X-Method'] := req.command;
  res.customHeaders.values['X-Auth'] := req.rawHeaders.values['Authorization'];
  res.customHeaders.values['X-Cookie'] := req.rawHeaders.values['Cookie'];
  res.customHeaders.values['X-Key'] := req.rawHeaders.values['X-Key'];
  res.customHeaders.values['X-Type'] := req.rawHeaders.values['Content-Type'];

  if req.document = '/bad-status' then begin
    res.responseNo := 699;
    res.responseText := 'Invalid';
    res.contentText := 'invalid';
    exit;
  end;

  if req.document = '/drop' then begin
    context.connection.disconnect;
    exit;
  end;

  if req.document = '/slow' then
    TThread.sleep(6500);

  if req.document = '/chain' then begin
    res.responseNo := 302;
    res.location := '/redirect';
    res.customHeaders.add('Set-Cookie: test=abc; Path=/');
  end
  else if req.document = '/scope' then begin
    res.customHeaders.add('Set-Cookie: scoped=yes; Path=/private');
    res.contentText := 'ok';
  end
  else if (req.document = '/redirect') or (req.document = '/permanent') then begin
    if req.document = '/redirect' then
      res.responseNo := 302
    else
      res.responseNo := 308;
    res.location := req.rawHeaders.values['X-Target'];
  end
  else if req.document = '/invalid' then begin
    res.responseNo := 422;
    res.contentType := 'application/problem+json';
    res.contentText := '{"error":1}';
    res.customHeaders.add('Set-Cookie: test=abc; Path=/');
  end
  else if req.document = '/empty' then
    res.responseNo := 204
  else if req.document = '/html' then begin
    res.contentType := 'text/html';
    res.contentText := '<p>ok</p>';
  end
  else if req.document = '/echo' then begin
    res.contentType := 'application/octet-stream';
    if req.formParams <> '' then
      res.contentStream := TStringStream.Create(req.formParams, TEncoding.ASCII)
    else
      res.contentStream := TMemoryStream.Create;
    if assigned(req.postStream) then
      res.contentStream.copyFrom(req.postStream, 0);
    res.contentStream.position := 0;
  end
  else begin
    res.contentText := req.document;
    if req.queryParams <> '' then
      res.contentText := res.contentText + '?' + req.queryParams;
  end;
end;

procedure check(condition: boolean; const description: string);
begin
  if not condition then
    raise Exception.Create('HTTP: ' + description);
end;

procedure testHeaders(const url: string);
var
  client: IHttpClient;
  reply: IHttpResponse;
begin
  client := THttpRequest.new.baseUrl(url).bearerAuthentication('first')
    .bearerAuthentication('second').apiKey('X-Key', 'common');
  reply := client.setHeader('x-key', 'old').setHeader('X-KEY', 'once').get('headers');
  check(reply.responseDetails.headerValue('x-auth') = 'Bearer second', 'renovacao do token');
  check(reply.responseDetails.headerValue('X-Key') = 'once', 'prioridade do header temporario');
  check(length(reply.requestDetails.headers) = 2, 'headers duplicados');

  reply := client.basicAuthentication('user', 'pass', false).get('headers');
  check(reply.responseDetails.headerValue('X-Auth') = 'Basic dXNlcjpwYXNz', 'Basic');
  check(reply.responseDetails.headerValue('X-Key') = 'common', 'restauracao do header comum');
  reply := client.removeCommonHeader('x-key').get('headers');
  check(reply.responseDetails.headerValue('X-Auth') = 'Bearer second', 'Basic temporario');
  check(reply.responseDetails.headerValue('X-Key') = '', 'remocao do header comum');

  reply := client.clearCommonHeaders.setHeader('X-Key', 'once').removeHeader('X-KEY').get('headers');
  check(length(reply.requestDetails.headers) = 0, 'limpeza dos headers');
end;

procedure testHeaderScope(const url: string);
var
  client, other: IHttpClient;
  reply: IHttpResponse;
  source: TStringStream;
begin
  client := THttpRequest.new.baseUrl(url).apiKey('X-Key', 'common');
  other := THttpRequest.new.baseUrl(url);
  reply := other.get('headers');
  check(reply.success and (reply.responseDetails.headerValue('X-Key') = ''), 'isolamento entre clientes');

  reply := client.apiKey('X-Key', 'once', false).get('drop');
  check(reply.hasError and (reply.requestDetails.headerValue('X-Key') = 'once'), 'chave temporaria na falha');
  reply := client.get('headers');
  check(reply.responseDetails.headerValue('X-Key') = 'common', 'limpeza apos falha de transporte');

  client.setCommonHeader('Content-Type', 'text/plain');
  reply := client.setHeader('content-type', 'application/xml').post('echo', '<ok/>');
  check(reply.responseDetails.headerValue('X-Type') = 'application/xml', 'tipo temporario sobre o comum');
  source := TStringStream.Create('sample', TEncoding.UTF8);
  try
    reply := client.putStream('echo', source, 'text/csv');
    check(reply.responseDetails.headerValue('X-Type') = 'text/csv', 'tipo explicito do stream');
    reply := client.postStream('echo', source);
    check(reply.responseDetails.headerValue('X-Type') = 'text/plain', 'tipo comum do stream');
  finally
    source.free;
  end;

  reply := client.post('echo', TFormData.new.addField('id', '42'));
  check(reply.responseDetails.headerValue('X-Type').startsWith('multipart/form-data; boundary='),
    'boundary do multipart sobre o tipo comum');
  reply := client.post('echo', 'text');
  check(reply.responseDetails.headerValue('X-Type') = 'text/plain', 'tipo comum preservado apos multipart');
end;

procedure testUrlRules;
var
  urls: TNetHttpUrl;
  changed: boolean;
  target, query, resolved: string;
  params: IQueryParams;

  procedure rejectBase(const value: string);
  begin
    try
      urls.setBaseUrl(value, changed);
      check(false, 'base invalida aceita: ' + value);
    except
      on EArgumentException do;
    end;
    check(urls.resolve('items') = 'https://example.test/v1/items', 'base anterior preservada');
  end;

  procedure rejectTarget(const value: string);
  begin
    try
      urls.resolve(value);
      check(false, 'destino invalido aceito: ' + value);
    except
      on EArgumentException do;
    end;
  end;

begin
  urls := default (TNetHttpUrl);
  check(not urls.hasBaseUrl, 'sem URL base');
  urls.setBaseUrl(' https://example.test/v1/// ', changed);
  check(urls.hasBaseUrl and not changed, 'primeira URL base');
  check(urls.resolve('') = 'https://example.test/v1', 'caminho vazio');
  check(urls.resolve('?page=1') = 'https://example.test/v1?page=1', 'somente query');
  check(urls.resolve('items?to=https://example.test') = 'https://example.test/v1/items?to=https://example.test',
    'URL como valor de parametro');

  rejectBase('ftp://example.test');
  rejectBase('https://user@example.test');
  rejectBase('https://example.test:65536');
  rejectBase('https://example.test/?x=1');
  rejectBase('https://example.test/#part');
  rejectTarget('//other.test/path');
  rejectTarget('http://example.test');
  rejectTarget('https://example.test:8443/path');
  rejectTarget('items\path');
  rejectTarget('items' + #13 + #10);

  params := TQueryParams.new.add('q', 'a b+*~');
  resolved := urls.resolve('/items?x=1&#part', params);
  check(resolved = 'https://example.test/v1/items?x=1&q=a%20b%2B%2A~#part', 'query antes do fragmento');
  TNetHttpUrl.splitRequestUrl(resolved, target, query);
  check((query = 'x=1&q=a%20b%2B%2A~') and (target = 'https://example.test/v1/items?' + query),
    'diagnostico sem fragmento');
  TNetHttpUrl.splitRequestUrl('https://example.test/#part?x', target, query);
  check((query = '') and (target = 'https://example.test/'), 'fragmento sem query');

  urls.setBaseUrl('https://EXAMPLE.test/v2', changed);
  check(not changed, 'mesma origem');
  urls.setBaseUrl('https://other.test', changed);
  check(changed, 'mudanca de origem');
  urls.setBaseUrl('', changed);
  check(changed and not urls.hasBaseUrl, 'limpeza da origem');
end;

procedure testUrls(api, other: TLocalApi);
var
  client: IHttpClient;
  reply: IHttpResponse;
  params: IQueryParams;
begin
  client := THttpRequest.new.baseUrl(api.url + '/v1///').bearerAuthentication('sample');
  params := TQueryParams.new.add('q', 'a b&+' + #$00E7);
  reply := client.get('/items?page=2#fragment', params);
  check(reply.data = '/v1/items?page=2&q=a%20b%26%2B%C3%A7', 'query recebida: ' + reply.data);
  check(reply.requestDetails.url = api.url + reply.data, 'URL resolvida');
  check(client.get('items').data = '/v1/items', 'caminho relativo');
  check(client.get(api.url + '/items').data = '/items', 'URL absoluta da mesma origem');
  try
    client.get(other.url + '/blocked');
    check(false, 'origem diferente deveria ser recusada');
  except
    on EArgumentException do;
  end;

  reply := client.baseUrl(api.url).setHeader('X-Target', other.url + '/blocked').get('redirect');
  check((reply.statusCode = 302) and (other.hits = 0), 'redirecionamento automatico');
  reply := client.setHeader('X-Target', other.url + '/blocked').get('permanent');
  check(((reply.statusCode = 308) or reply.hasError) and (other.hits = 0), 'reenvio HTTP 308');
  reply := client.baseUrl(other.url).get('headers');
  check((other.hits = 1) and (reply.responseDetails.headerValue('X-Auth') = ''), 'troca de origem');
  check(client.baseUrl('').get(api.url + '/items').data = '/items', 'remocao da URL base');
end;

function readBytes(const reply: IHttpResponse): TBytes;
var
  buffer: TBytesStream;
begin
  buffer := TBytesStream.Create;
  try
    reply.saveToStream(buffer);
    result := copy(buffer.bytes, 0, buffer.size);
  finally
    buffer.free;
  end;
end;

procedure expectInvalid(const description: string; const action: TProc);
begin
  try
    action();
  except
    on e: EArgumentException do begin
      check(not e.message.contains('private-value'), 'valor exposto na excecao');
      exit;
    end;
  end;
  check(false, 'entrada invalida aceita: ' + description);
end;

procedure testInvalidHeaders(const url: string);
var
  client: IHttpClient;
  reply: IHttpResponse;
begin
  client := THttpRequest.new.baseUrl(url).setCommonHeader('X-Key', 'original');
  expectInvalid('nome vazio',
      procedure
    begin
      client.setHeader('', 'v');
    end);
  expectInvalid('espaco',
    procedure
    begin
      client.setHeader('Bad Name', 'v');
    end);
  expectInvalid('dois-pontos',
    procedure
    begin
      client.setCommonHeader('Bad:Name', 'v');
    end);
  expectInvalid('nome de API key',
    procedure
    begin
      client.apiKey('Bad' + #10, 'v');
    end);
  expectInvalid('CRLF',
    procedure
    begin
      client.setHeader('X-Key', 'private-value' + #13#10 + 'X: y');
    end);
  expectInvalid('NUL',
    procedure
    begin
      client.setCommonHeader('X-Key', 'private-value' + #0);
    end);
  expectInvalid('DEL',
    procedure
    begin
      client.setHeader('X-Key', #127);
    end);
  expectInvalid('remocao',
    procedure
    begin
      client.removeHeader(' ');
    end);
  expectInvalid('Content-Length',
    procedure
    begin
      client.setHeader('content-LENGTH', '0');
    end);
  expectInvalid('Transfer-Encoding',
    procedure
    begin
      client.setCommonHeader('Transfer-Encoding', 'chunked');
    end);
  expectInvalid('Basic',
    procedure
    begin
      client.basicAuthentication('a:b', 'private-value', false);
    end);
  expectInvalid('Bearer',
    procedure
    begin
      client.bearerAuthentication('private-value' + #10);
    end);

  reply := client.setHeader('X-Valid_1', 'a:b').get('headers');
  check(reply.success and (reply.responseDetails.headerValue('X-Key') = 'original'),
    'header invalido nao substitui o anterior');
end;

procedure testInvalidParams(api: TLocalApi);
var
  client: IHttpClient;
  params: IQueryParams;
  form: IFormData;
  reply: IHttpResponse;
  source: TStringStream;
  events, before: integer;
  missing: string;
begin
  before := api.hits;
  events := 0;
  client := THttpRequest.new;
  client.onMonitor(
    procedure(const event: THttpMonitorEvent)
    begin
      inc(events);
    end);
  try
    expectInvalid('URL vazia',
      procedure
      begin
        client.get('');
      end);
    expectInvalid('URL relativa sem base',
      procedure
      begin
        client.get('/items');
      end);
    expectInvalid('URL com CRLF',
      procedure
      begin
        client.get(api.url + #13#10);
      end);
    client.baseUrl(api.url).setHeader('X-Key', 'once');
    expectInvalid('POST sem parametros',
      procedure
      begin
        client.post('echo', IQueryParams(nil));
      end);
    expectInvalid('POST sem multipart',
      procedure
      begin
        client.post('echo', IFormData(nil));
      end);
    expectInvalid('PUT sem chave',
      procedure
      begin
        client.put('echo', ' ', 'v');
      end);
    expectInvalid('stream ausente',
      procedure
      begin
        client.postStream('echo', nil);
      end);
    expectInvalid('arquivo vazio',
      procedure
      begin
        client.putFile('echo', '');
      end);
    source := TStringStream.Create('text');
    try
      expectInvalid('tipo do stream',
        procedure
        begin
          client.postStream('echo', source, 'text/plain' + #0);
        end);
    finally
      source.free;
    end;

    params := TQueryParams.new.add('q', '').add('q', 'a' + #13#10 + 'b');
    expectInvalid('nome vazio',
      procedure
      begin
        params.add('', 'v');
      end);
    expectInvalid('controle na chave',
      procedure
      begin
        params.add('x' + #9, 'v');
      end);
    check(params.getContent = 'q=&q=a%0D%0Ab', 'valores vazios e quebras codificadas');

    form := TFormData.new.addField('id', '42');
    expectInvalid('nome multipart vazio',
      procedure
      begin
        form.addField(' ', 'v');
      end);
    expectInvalid('aspas no campo',
      procedure
      begin
        form.addField('x"y', 'v');
      end);
    expectInvalid('controle no campo',
      procedure
      begin
        form.addField('x' + #10, 'v');
      end);
    expectInvalid('aspas no arquivo',
      procedure
      begin
        form.addFile('file', 'x"y.txt');
      end);
    missing := TPath.combine(TPath.getTempPath, TPath.getRandomFileName);
    try
      form.addFile('file', missing);
      check(false, 'arquivo inexistente aceito');
    except
      on EFOpenError do;
    end;

    check((api.hits = before) and (events = 0), 'entrada invalida iniciou requisicao');
    check(length(form.fields) = 1, 'campos alterados apos falha');
    reply := client.post('echo', form);
    check(reply.success and (events = 2) and (reply.requestDetails.headerValue('X-Key') = ''),
      'reutilizacao depois de falhas de preparo');
    check(not TEncoding.UTF8.getString(readBytes(reply)).contains(extractFileName(missing)),
      'arquivo inexistente alterou o multipart');
    check(client.get('', nil).success, 'GET com URL base e query opcional');
  finally
    client.onMonitor(nil);
  end;
end;

procedure testBodies(const url: string);
var
  client: IHttpClient;

  procedure verify(const reply: IHttpResponse; const method, body, mediaType: string);
  begin
    check(reply.success and (reply.responseDetails.headerValue('X-Method') = method), method + ' verbo');
    check(reply.responseDetails.headerValue('X-Type') = mediaType, method + ' tipo');
    check(reply.requestDetails.body = body, method + ' diagnostico');
    check(TEncoding.UTF8.getString(readBytes(reply)) = body, method + ' corpo recebido');
  end;

const
  json = '{"nome":"a'#$00E7'ao"}';
  form = 'application/x-www-form-urlencoded';
begin
  client := THttpRequest.new.baseUrl(url);
  verify(client.post('echo', json), 'POST', json, 'application/json');
  verify(client.put('echo', json), 'PUT', json, 'application/json');
  verify(client.patch('echo', json), 'PATCH', json, 'application/json');
  verify(client.delete('echo', json), 'DELETE', json, 'application/json');
  verify(client.post('echo', TQueryParams.new.add('q', 'a b&+')), 'POST', 'q=a+b%26%2B', form);
  verify(client.put('echo', 'q', 'a=b'), 'PUT', 'q=a%3Db', form);
end;

procedure testRequestCleanup(api: TLocalApi);
var
  client: IHttpClient;
  reply: IHttpResponse;
  info: THttpRequestInfo;
  source: TStringStream;
  before, events: integer;
begin
  events := 0;
  before := api.hits;
  client := THttpRequest.new.baseUrl(api.url).apiKey('X-Key', 'common').onMonitor(
    procedure(const event: THttpMonitorEvent)
    begin
      inc(events);
    end);

  source := TStringStream.Create('sample', TEncoding.UTF8);
  try
    source.position := 3;
    try
      client.setHeader('X-Key', 'once').putStream('//invalid', source);
      check(false, 'destino invalido aceito no envio de stream');
    except
      on EArgumentException do;
    end;
    check(source.position = 3, 'posicao do stream apos falha no preparo');
    check((api.hits = before) and (events = 0), 'preparo invalido sem envio ou eventos');

    reply := client.postStream('echo', source);
    check(reply.success and (reply.responseDetails.headerValue('X-Key') = 'common'),
      'limpeza de header temporario apos falha no preparo');
    check((events = 2) and (source.position = 3), 'reutilizacao do stream e do monitor');
  finally
    source.free;
  end;

  reply := client.post('echo', TFormData.new.addField('id', '42'));
  check(reply.success and (reply.requestDetails.bodyKind = hbMultipart), 'preparo multipart');
  reply := client.post('echo', '');
  info := reply.requestDetails;
  check(reply.success and (info.bodyKind = hbText) and (info.contentLength = 0) and
    (length(info.fields) = 0), 'texto vazio apos multipart');

  reply := client.get('plain');
  info := reply.requestDetails;
  check(reply.success and (info.bodyKind = hbNone) and (info.body = '') and
    (info.contentLength = 0) and (info.contentType = ''), 'GET sem dados do POST anterior');
end;

procedure testResponses(const url: string);
var
  client: IHttpClient;
  reply: IHttpResponse;
  info: THttpResponseInfo;
begin
  client := THttpRequest.new.baseUrl(url);
  reply := client.get('invalid');
  info := reply.responseDetails;
  check((info.statusCode = 422) and info.httpError and not info.success and not info.hasError, 'HTTP 422');
  check(info.isJson and info.isText and (info.body = '{"error":1}'), 'problem+json');
  check((info.contentLength = 11) and (info.declaredContentLength = 11), 'tamanho da resposta');
  check((length(info.cookies) = 1) and (info.cookies[0].value = 'abc'), 'cookie');
  info.cookies[0].value := 'changed';
  info.headers[0].value := 'changed';
  check((reply.responseDetails.cookies[0].value = 'abc') and
    (reply.responseDetails.headers[0].value <> 'changed'), 'copia independente da resposta');
  reply := client.delete('empty');
  check((reply.statusCode = 204) and reply.success and not reply.hasContent, 'DELETE sem corpo');
  reply := client.get('html');
  check(reply.isText and not reply.isJson and (reply.data = '<p>ok</p>'), 'HTML');
  check(client.get('plain').data = '/plain', 'texto simples');
end;

procedure testResponseLifetime(const url: string);
var
  client: IHttpClient;
  reply, failure: IHttpResponse;
  info: THttpResponseInfo;
  content: TBytes;
begin
  client := THttpRequest.new.baseUrl(url);
  reply := client.get('plain');
  failure := client.get('drop');
  client := nil;

  //Read after releasing the client, before the text cache has been populated.
  content := readBytes(reply);
  check(TEncoding.UTF8.getString(content) = '/plain', 'stream independente do cliente');
  check(reply.data = '/plain', 'leitura de texto depois de saveToStream');
  check(TEncoding.UTF8.getString(readBytes(reply)) = reply.data, 'releitura do stream');
  check(reply.requestDetails.url = url + '/plain', 'URL preservada na resposta');
  check(reply.requestInfo.startsWith('GET ' + url + '/plain'), 'diagnostico da resposta');

  info := failure.responseDetails;
  check(info.hasError and not info.hasResponse and not info.httpError, 'falha de transporte');
  check((info.errorMessage <> '') and (info.exceptionClass <> '') and
    (info.errorType = failure.errorType), 'metadados da falha');
  check((info.finishedAt >= failure.requestDetails.startedAt) and
    (info.durationMs = failure.requestDetails.durationMs), 'tempo da falha');
  check(failure.requestInfo.contains(info.errorMessage), 'diagnostico da falha');
  check((failure.data = '') and (length(readBytes(failure)) = 0), 'falha sem conteudo');

  reply := THttpRequest.new.get(url + '/plain');
  check(reply.success and (reply.data = '/plain'), 'stream da RTL sem URL base');
end;

procedure testFiles(const url: string);
var
  client: IHttpClient;
  reply: IHttpResponse;
  source: TMemoryStream;
  fileName: string;
  payload, saved: TBytes;
  i: integer;

  procedure verify(const response: IHttpResponse; const name: string);
  var
    received: TBytes;
  begin
    check(response.success and not response.isText and (response.data = ''), name + ' resposta binaria');
    received := readBytes(response);
    check((length(received) = length(payload)) and
      compareMem(@received[0], @payload[0], length(payload)), name + ' bytes');
    check(response.requestDetails.contentLength = length(payload), name + ' tamanho');
  end;

begin
  client := THttpRequest.new.baseUrl(url);
  setLength(payload, 131097);
  for i := 0 to high(payload) do
    payload[i] := i mod 256;

  fileName := TPath.getTempFileName;
  try
    TFile.writeAllBytes(fileName, payload);
    source := TMemoryStream.Create;
    try
      source.loadFromFile(fileName);
      source.position := 17;
      verify(client.postStream('echo', source), 'postStream');
      check(source.position = 17, 'posicao apos POST');
      verify(client.putStream('echo', source, 'image/png'), 'putStream');
      check(source.position = 17, 'posicao apos PUT');
      reply := client.postStream('drop', source);
      check(reply.hasError and (source.position = 17), 'posicao apos falha');
    finally
      source.free;
    end;

    verify(client.postFile('echo', fileName), 'postFile');
    reply := client.putFile('echo', fileName);
    verify(reply, 'putFile');
    check(reply.requestDetails.fileName = extractFileName(fileName), 'nome sem diretorio');
    reply.saveFile(fileName);
    saved := TFile.readAllBytes(fileName);
    check((length(saved) = length(payload)) and compareMem(@saved[0], @payload[0], length(payload)), 'saveFile');

    reply := client.post('echo', TFormData.new.addField('id', '42').addFile('file', fileName));
    check(reply.success and (reply.contentLength > length(payload)), 'multipart recebido');
    check(reply.responseDetails.headerValue('X-Type').contains('boundary='), 'multipart boundary');
    check((length(reply.requestDetails.fields) = 2) and
      (reply.requestDetails.fields[1].value = extractFileName(fileName)), 'campos multipart');
  finally
    TFile.delete(fileName);
  end;
end;

procedure testMonitor(const url: string);
var
  client: IHttpClient;
  reply: IHttpResponse;
  first, last: THttpMonitorEvent;
  count, previousId: integer;
  broken: TFailingStream;

  procedure verifyPair(kind: THttpMonitorKind);
  begin
    check((count = 2) and (first.kind = hmStarted) and (last.kind = kind), 'ordem dos eventos');
    check((first.requestId = last.requestId) and (first.requestId <> previousId), 'id dos eventos');
    check(last.response.durationMs = last.request.durationMs, 'duracao dos eventos');
    previousId := last.requestId;
    count := 0;
  end;

begin
  count := 0;
  previousId := 0;
  client := THttpRequest.new.baseUrl(url).onMonitor(
    procedure(const event: THttpMonitorEvent)
    begin
      inc(count);
      if count = 1 then
        first := event
      else
        last := event;
    end);

  reply := client.setHeader('X-Key', 'sample').post('invalid', '{}');
  verifyPair(hmHttpError);
  check((last.response.statusCode = 422) and (last.response.body = reply.data), 'evento HTTP 422');
  check((first.request.body = '{}') and (first.request.headerValue('x-key') = 'sample'), 'evento inicial');
  first.request.headers[0].value := 'changed';
  check(reply.requestDetails.headerValue('X-Key') = 'sample', 'copia independente da requisicao');

  reply := client.get('bad-status');
  verifyPair(hmTransportError);
  check((reply.errorType = heInvalidResponse) and not reply.hasResponse
    and (last.response.errorType = heInvalidResponse), 'codigo HTTP fora do intervalo');

  reply := client.get('drop');
  verifyPair(hmTransportError);
  check(reply.hasError and not reply.hasResponse and (reply.statusCode = 0), 'queda de conexao');
  check(last.response.hasError and (last.response.errorType = reply.errorType)
    and (last.response.errorCode = reply.errorCode) and (last.response.errorMessage = reply.errorMessage)
    and (last.response.finishedAt > 0) and (last.localExceptionClass = ''), 'evento de falha');

  reply := client.setHeader('X-Target', url + '/plain').get('permanent');
  if reply.hasError then begin
    verifyPair(hmTransportError);
    check((reply.errorType = heReplayBlocked) and (reply.errorCode = 0)
      and (last.response.errorType = heReplayBlocked), 'bloqueio de reenvio sem erro de rede');
  end
  else begin
    verifyPair(hmCompleted);
    check(reply.statusCode = 308, 'resposta 308 sem reenvio');
  end;

  reply := client.handleRedirects(true).setHeader('X-Target', url + '/plain').get('chain');
  verifyPair(hmCompleted);
  check(reply.success and (first.request.redirectCount = 0) and (last.request.redirectCount = 2)
    and (reply.requestDetails.redirectCount = 2) and (last.request.url = url + '/plain'),
    'um par de eventos para a cadeia de redirects');
  client.handleRedirects(false);
  reply := client.get('plain');
  verifyPair(hmCompleted);
  check(reply.success and last.response.success, 'recuperacao apos falha');

  broken := TFailingStream.Create;
  try
    broken.size := 32;
    fillChar(broken.memory^, 32, 0);
    broken.position := 13;
    broken.failRestore := true;
    try
      client.postStream('echo', broken);
      check(false, 'excecao do stream deveria ser propagada');
    except
      on EStreamError do;
    end;
    verifyPair(hmException);
    check((last.response.exceptionClass = 'EStreamError') and (last.localExceptionClass = 'EStreamError')
      and (last.localErrorMessage <> '') and not last.localErrorMessage.contains('intencional'),
      'classe e mensagem segura da excecao');
    check(last.response.hasResponse and (last.response.statusCode = 200)
      and last.response.hasError and not last.response.success, 'resposta preservada na falha de limpeza');

    broken.failRestore := false;
    broken.position := 13;
    broken.failRestore := true;
    try
      client.postStream('drop', broken);
      check(false, 'falha de limpeza deveria ser propagada');
    except
      on EStreamError do;
    end;
    verifyPair(hmException);
    check((last.localExceptionClass = 'EStreamError') and not last.response.hasResponse
      and last.response.hasError and (last.response.exceptionClass <> 'EStreamError')
      and (last.response.errorMessage <> ''), 'falhas de transporte e limpeza simultaneas');
  finally
    broken.free;
  end;

  client.onMonitor(
    procedure(const event: THttpMonitorEvent)
    begin
      inc(count);
      raise Exception.Create('falha intencional no callback');
    end);
  check(client.get('plain').success and (count = 2), 'isolamento do callback');
  client.onMonitor(nil);
  check(client.get('plain').success and (count = 2), 'desativacao do callback');
end;

procedure testMonitorScope(api: TLocalApi);
var
  client, other: IHttpClient;
  firstId, lastId, count, otherCount, before: integer;
  blocked: boolean;
begin
  count := 0;
  otherCount := 0;
  firstId := 0;
  lastId := 0;
  blocked := false;
  client := THttpRequest.new.baseUrl(api.url);
  other := THttpRequest.new.baseUrl(api.url);
  client.onMonitor(
    procedure(const event: THttpMonitorEvent)
    begin
      inc(count);
      if event.kind = hmStarted then begin
        firstId := event.requestId;
        client.onMonitor(nil);
        try
          client.get('recursive');
        except
          on EInvalidOpException do
            blocked := true;
        end;
        if other.get('plain').success then
          inc(otherCount);
      end
      else if event.kind = hmCompleted then
        lastId := event.requestId;
    end);
  try
    try
      client.get('//invalid');
      check(false, 'destino invalido aceito');
    except
      on EArgumentException do;
    end;
    check(count = 0, 'falha de preparo nao inicia monitoramento');

    before := api.hits;
    check(client.get('plain').success, 'requisicao monitorada');
    check(blocked and (otherCount = 1) and (api.hits = before + 2), 'recursao e isolamento entre clientes');
    check((count = 2) and (firstId <> 0) and (firstId = lastId), 'callback preservado ate o fim');
    check(client.get('plain').success and (count = 2), 'proxima requisicao sem callback');
  finally
    client.onMonitor(nil);
  end;
end;

procedure testSession(api, other: TLocalApi);
var
  client: IHttpClient;
  reply: IHttpResponse;
  before: integer;

  function cookies(const path: string): string;
  begin
    result := client.get(api.url + path).responseDetails.headerValue('X-Cookie');
  end;

begin
  client := THttpRequest.new;
  client.get(api.url + '/invalid');
  check(cookies('/plain') = '', 'cookies desativados por padrao');
  client.allowCookies(true).get(api.url + '/invalid');
  check(cookies('/plain') = 'test=abc', 'cookie da sessao');
  client.setHeader('Cookie', 'manual=yes');
  check(cookies('/plain') = 'manual=yes', 'cookie explicito');
  client.clearCookies;
  check(cookies('/plain') = '', 'limpeza da sessao');
  client.get(api.url + '/scope');
  check(cookies('/private/items') = 'scoped=yes', 'caminho do cookie');
  check(cookies('/private2') = '', 'limite do caminho');
  client.allowCookies(false).allowCookies(true);
  check(cookies('/private/items') = '', 'desativar limpa a sessao');

  client.get(api.url + '/invalid');
  reply := client.get(other.url + '/plain');
  check(reply.responseDetails.headerValue('X-Cookie') = '', 'isolamento por porta');
  check(cookies('/plain') = '', 'troca de origem');

  client.setCommonHeader('X-Target', api.url + '/plain');
  check(client.get(api.url + '/redirect').statusCode = 302, 'redirect desativado sem base');
  expectInvalid('limite de redirects',
    procedure
    begin
      client.handleRedirects(true, 0);
    end);
  client.baseUrl(api.url).handleRedirects(true, 1);
  reply := client.get('chain');
  check(reply.statusCode = 302, 'limite de redirects');
  client.clearCookies.handleRedirects(true);
  reply := client.get('chain');
  check((reply.data = '/plain') and (reply.requestDetails.url = api.url + '/plain')
    and (reply.responseDetails.headerValue('X-Cookie') = 'test=abc'), 'redirect e cookies');
  check(client.post('redirect', '{}').statusCode = 302, 'POST sem reenvio');
  before := other.hits;
  client.setCommonHeader('X-Target', other.url + '/blocked');
  check(client.get('redirect').statusCode = 302, 'bloqueio entre origens');
  reply := client.get('permanent');
  check(((reply.statusCode = 308) or reply.hasError) and (other.hits = before), 'bloqueio 308');
  client.handleRedirects(false).setCommonHeader('X-Target', api.url + '/plain');
  check(client.get('redirect').statusCode = 302, 'desativar redirects');
end;

procedure testTimeout(const url: string);
var
  client: IHttpClient;
  reply: IHttpResponse;
  last: THttpMonitorEvent;
begin
  client := THttpRequest.new.baseUrl(url);
  try
    client.connectionTimeout(0);
    check(false, 'timeout de conexao invalido');
  except
    on EArgumentOutOfRangeException do;
  end;
  try
    client.responseTimeout(0);
    check(false, 'timeout de resposta invalido');
  except
    on EArgumentOutOfRangeException do;
  end;

  client.onMonitor(
    procedure(const event: THttpMonitorEvent)
    begin
      last := event;
    end);

  //WinHTTP may check response deadlines in multi-second intervals.
  //Exercise classification with a long delay, not a wall-clock precision assertion.
  reply := client.responseTimeout(200).post('slow', '{}');
  check(reply.hasError and not reply.hasResponse and (reply.errorType = heTimeout),
    'timeout de resposta, tipo ' + intToStr(ord(reply.errorType)) + ', codigo ' + intToStr(reply.errorCode));
  check((last.kind = hmTransportError) and (last.response.errorType = heTimeout) and
    (last.response.errorCode = reply.errorCode), 'evento de timeout');

  reply := client.connectionTimeout(5000).responseTimeout(5000).get('plain');
  check(reply.success and (reply.data = '/plain') and (last.kind = hmCompleted),
    'reutilizacao do cliente apos timeout');
end;

procedure testNetHttpClient;
var
  api, other: TLocalApi;
begin
  api := TLocalApi.Create;
  try
    other := TLocalApi.Create;
    try
      writeln('HTTP validation');
      testInvalidHeaders(api.url);
      testInvalidParams(api);
      writeln('HTTP headers');
      testHeaders(api.url);
      testHeaderScope(api.url);
      writeln('HTTP URLs');
      testUrlRules;
      testUrls(api, other);
      writeln('HTTP bodies');
      testBodies(api.url);
      testRequestCleanup(api);
      writeln('HTTP responses');
      testResponses(api.url);
      testResponseLifetime(api.url);
      writeln('HTTP files');
      testFiles(api.url);
      writeln('HTTP monitor');
      testMonitor(api.url);
      testMonitorScope(api);
      writeln('HTTP cookies and redirects');
      testSession(api, other);
      writeln('HTTP timeout');
      flush(output);
      testTimeout(api.url);
      writeln('HTTP server shutdown');
      flush(output);
    finally
      other.free;
    end;
  finally
    api.free;
  end;
end;

end.
