unit netHttpHeaders;

interface

uses
  System.Net.URLClient;

type
  TNetHttpHeaders = record
  private
    fCommonHeaders: TNameValueArray;
    fHeaders: TNameValueArray;

    procedure setCredential(const headerName, value: string; common: boolean);
  public
    class function indexOf(const headers: TNameValueArray; const key: string): integer; static;
    class function valueOf(const headers: TNameValueArray; const name: string): string; static;
    class procedure putHeader(var headers: TNameValueArray; const key, value: string); static;

    procedure setHeader(const key, value: string);
    procedure setCommonHeader(const key, value: string);
    procedure removeHeader(const key: string);
    procedure removeCommonHeader(const key: string);
    procedure clearHeaders;
    procedure clearCommonHeaders;

    procedure basicAuthentication(const username, password: string; common: boolean);
    procedure bearerAuthentication(const token: string; common: boolean);
    procedure jwtAuthentication(const token: string; common: boolean);
    procedure apiKey(const headerName, value: string; common: boolean);

    function build(const defaultContentType: string = ''): TNameValueArray;
    function buildMultipart: TNameValueArray;
    function buildStream(const mediaType: string): TNameValueArray;
  end;

implementation

uses
  System.SysUtils,
  System.NetEncoding;

class function TNetHttpHeaders.indexOf(const headers: TNameValueArray; const key: string): integer;
var
  n: integer;
begin
  for n := 0 to high(headers) do
    if sameText(headers[n].name, key) then
      exit(n);

  result := -1;
end;

class function TNetHttpHeaders.valueOf(const headers: TNameValueArray; const name: string): string;
var
  index: integer;
begin
  index := indexOf(headers, name);

  if index < 0 then
    exit('');

  result := headers[index].value;
end;

procedure validateHeaderName(const name: string);
var
  ch: char;
begin
  if name.isEmpty then
    raise EArgumentException.Create('Nome do header HTTP vazio.');

  for ch in name do
    if not charInSet(ch, ['a' .. 'z', 'A' .. 'Z', '0' .. '9', '!', '#', #36, '%', '&', #39,
        '*', '+', '-', '.', '^', '_', #96, '|', '~'])
    then
      raise EArgumentException.Create('Nome do header HTTP invalido.');
end;

procedure validateHeaderValue(const value: string);
var
  ch: char;
begin
  for ch in value do
    if ((ord(ch) < 32) and (ch <> #9)) or (ord(ch) = 127) then
      raise EArgumentException.Create('Caractere de controle no valor do header HTTP.');
end;

class procedure TNetHttpHeaders.putHeader(var headers: TNameValueArray; const key, value: string);
var
  index: integer;
begin
  validateHeaderName(key);
  validateHeaderValue(value);

  if sameText(key, 'Content-Length') or sameText(key, 'Transfer-Encoding') then
    raise EArgumentException.Create('Header gerenciado pelo transporte HTTP.');

  index := TNetHttpHeaders.indexOf(headers, key);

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
  index := TNetHttpHeaders.indexOf(headers, key);

  if index < 0 then
    exit;

  for n := index to high(headers) - 1 do
    headers[n] := headers[n + 1];

  setLength(headers, length(headers) - 1);
end;

procedure TNetHttpHeaders.setHeader(const key, value: string);
begin
  putHeader(fHeaders, key, value);
end;

procedure TNetHttpHeaders.setCommonHeader(const key, value: string);
begin
  putHeader(fCommonHeaders, key, value);
end;

procedure TNetHttpHeaders.removeHeader(const key: string);
begin
  validateHeaderName(key);
  dropHeader(fHeaders, key);
end;

procedure TNetHttpHeaders.removeCommonHeader(const key: string);
begin
  validateHeaderName(key);
  dropHeader(fCommonHeaders, key);
end;

procedure TNetHttpHeaders.clearCommonHeaders;
begin
  fCommonHeaders := nil;
end;

procedure TNetHttpHeaders.setCredential(const headerName, value: string; common: boolean);
begin
  if common then
    setCommonHeader(headerName, value)
  else
    setHeader(headerName, value);
end;

procedure TNetHttpHeaders.basicAuthentication(const username, password: string; common: boolean);
var
  encoder: TBase64Encoding;
begin
  if username.contains(':') then
    raise EArgumentException.Create('Usuario Basic nao pode conter dois-pontos.');

  validateHeaderValue(username);
  validateHeaderValue(password);

  encoder := TBase64Encoding.Create(0);
  try
    setCredential('Authorization', 'Basic ' + encoder.encode(username + ':' + password), common);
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

procedure TNetHttpHeaders.jwtAuthentication(const token: string; common: boolean);
begin
  validateCredential(token);
  setCredential('Authorization', 'jwt ' + token.trim, common);
end;

procedure TNetHttpHeaders.bearerAuthentication(const token: string; common: boolean);
begin
  validateCredential(token);
  setCredential('Authorization', 'Bearer ' + token.trim, common);
end;

procedure TNetHttpHeaders.apiKey(const headerName, value: string; common: boolean);
begin
  validateCredential(value);

  setCredential(headerName, value, common);
end;

procedure TNetHttpHeaders.clearHeaders;
begin
  setLength(fHeaders, 0);
end;

function TNetHttpHeaders.build(const defaultContentType: string): TNameValueArray;
var
  pair: TNameValuePair;
begin
  result := copy(fCommonHeaders, 0, length(fCommonHeaders));

  for pair in fHeaders do
    putHeader(result, pair.name, pair.value);

  if (defaultContentType <> '') and (indexOf(result, 'Content-Type') < 0) then
    putHeader(result, 'Content-Type', defaultContentType);
end;

function TNetHttpHeaders.buildMultipart: TNameValueArray;
begin
  result := build;

  //The multipart stream supplies its own boundary.
  dropHeader(result, 'Content-Type');
end;

function TNetHttpHeaders.buildStream(const mediaType: string): TNameValueArray;
begin
  validateHeaderValue(mediaType);

  result := build('application/octet-stream');

  if mediaType.trim <> '' then
    putHeader(result, 'Content-Type', mediaType.trim);
end;

end.
