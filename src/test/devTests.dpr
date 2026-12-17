program devTests;

{$APPTYPE CONSOLE}
{$R *.res}

uses
  System.SysUtils,
  netHttpClient.test in 'netHttpClient.test.pas',
  FileInfo in '..\FileInfo.pas',
  PathUtils in '..\PathUtils.pas',
  RarUtils in '..\RarUtils.pas',
  uIniFiles in '..\uIniFiles.pas',
  JsonUtils in '..\JsonUtils.pas',
  JsonUtils.test in 'JsonUtils.test.pas',
  netHttpHeaders in '..\http\netHttpHeaders.pas',
  netHttpTypes in '..\http\netHttpTypes.pas',
  netHttpParams in '..\http\netHttpParams.pas',
  netHttpUrl in '..\http\netHttpUrl.pas',
  netHttpResponse in '..\http\netHttpResponse.pas',
  netHttpMonitor in '..\http\netHttpMonitor.pas',
  netHttpTransport in '..\http\netHttpTransport.pas',
  netHttpClient in '..\netHttpClient.pas';

begin
  System.ReportMemoryLeaksOnShutdown := True; //report mostra no terminal quando está fechando.

  try
    writeln('App tests');

    if (paramCount > 1)
      or ((paramCount = 1)
        and not sameText(paramStr(1), '--http')
        and not sameText(paramStr(1), '--json')
      )
    then
      raise Exception.Create('Uso: devTests [--http | --json]');

    if not sameText(paramStr(1), '--http') then
      TestarJsonUtils;

    if not sameText(paramStr(1), '--json') then
      testNetHttpClient;

    writeln('OK');
  except
    on e: Exception do begin
      writeln(e.className, ': ', e.message);
      exitCode := 1;
    end;
  end;

  readLn;

end.
