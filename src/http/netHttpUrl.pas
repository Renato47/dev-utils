unit netHttpUrl;

interface

uses
  netHttpTypes;

type
  TNetHttpUrl = record
  private
    fBaseUrl: string;

    function resolvePath(const url: string): string;
  public
    class function redirectUrl(const current, location: string): string; static;
    class procedure splitRequestUrl(const url: string; out requestUrl, queryString: string); static;

    procedure setBaseUrl(const value: string; out originChanged: boolean);
    function hasBaseUrl: boolean;
    function resolve(const url: string; const params: IQueryParams = nil): string;
  end;

implementation

uses
  System.SysUtils,
  System.Net.URLClient;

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

class function TNetHttpUrl.redirectUrl(const current, location: string): string;
var
  base: TURI;
  i: integer;
  target: string;
begin
  result := '';

  if (location = '') or location.startsWith('//') or location.startsWith('#') then
    exit;

  try
    validateUrlCharacters(location);

    base := httpUri(current);
    target := location.split(['#'])[0];

    if target.startsWith('?') then
      target := current.split(['?', '#'])[0] + target
    else if not target.contains('://') then begin
      if target.split(['/', '?'])[0].contains(':') then
        exit;

      if target.startsWith('/') then begin
        i := current.indexOfAny(['/', '?', '#'], current.indexOf('://') + 3);

        if i < 0 then
          i := length(current);

        target := current.substring(0, i) + target;
      end
      else
        target := TURI.pathRelativeToAbs(target, base);
    end;

    if sameOrigin(base, httpUri(target)) then
      result := target;
  except
    on EArgumentException do
      exit;

    on ENetException do
      exit;

    on EConvertError do
      exit;
  end;
end;

procedure TNetHttpUrl.setBaseUrl(const value: string; out originChanged: boolean);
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

  originChanged := (fBaseUrl <> '') and ((normalized = '') or not sameOrigin(TURI.Create(fBaseUrl), uri));
  fBaseUrl := normalized;
end;

function TNetHttpUrl.hasBaseUrl: boolean;
begin
  result := fBaseUrl <> '';
end;

function TNetHttpUrl.resolvePath(const url: string): string;
var
  i: integer;
begin
  validateUrlCharacters(url);

  if fBaseUrl = '' then begin
    if url = '' then
      raise EArgumentException.Create('URL vazia sem URL base.');

    httpUri(url);
    exit(url);
  end;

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

  validateUrlCharacters(query);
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

function TNetHttpUrl.resolve(const url: string; const params: IQueryParams): string;
begin
  result := appendQuery(resolvePath(url), params);
end;

class procedure TNetHttpUrl.splitRequestUrl(const url: string; out requestUrl, queryString: string);
var
  separator: integer;
begin
  requestUrl := url;

  separator := pos('#', requestUrl);

  if separator > 0 then
    setLength(requestUrl, separator - 1);

  separator := pos('?', requestUrl);

  if separator > 0 then
    queryString := copy(requestUrl, separator + 1, maxInt)
  else
    queryString := '';
end;

end.
