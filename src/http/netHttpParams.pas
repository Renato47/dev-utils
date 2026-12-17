unit netHttpParams;

interface

uses
  System.Net.Mime,
  netHttpTypes;

type
  TQueryParams = class(TInterfacedObject, IQueryParams)
  private
    fKeyValuePairs: TArray<TKeyValuePair>;
  public
    class function New: IQueryParams;

    function add(key, value: string): IQueryParams;
    function getContent: string;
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

function formContent(const pairs: TArray<TKeyValuePair>): string;

implementation

uses
  System.SysUtils;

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
