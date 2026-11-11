unit FileUtils;

interface

uses
  System.Classes,
  Winapi.Windows;

function showFile(aFilePath: string): boolean;

function copyFileHandle(aOrigem, aDestino: string): boolean;

function downloadFile(SourceFile, DestFile: string): boolean;

function executeFileAndWait(aFilePath: string; aParams: string = ''; aShowWindow: word = SW_SHOW): boolean;
function executeFile(aFilePath: string; aParams: string = ''): boolean;

function listFiles(aPath, aFileFilter: string; bIsExtractFileName: boolean = true): TStringList;
function selectFile(aFilter: string = ''; aDefaultPath: string = ''): string;

function selectFileToSave(
  const title, filter: string;
  const defaultExt: string = '';
  const initialFileName: string = '';
  const initialDir: string = ''): string;

implementation

uses
  Winapi.ShellAPI,
  Winapi.UrlMon,
  System.SysUtils,
  System.IOUtils,
  System.Types,
  Vcl.Dialogs;

function showFile(aFilePath: string): boolean;
begin
  result := fileExists(aFilePath);

  if result then
    shellExecute(mainInstance, 'open', PChar('explorer.exe'), PChar('/n, /select,' + aFilePath), nil, SW_SHOWMAXIMIZED);
end;

function copyFileHandle(aOrigem, aDestino: string): boolean;
begin
  if upperCase(aOrigem).equals(upperCase(aDestino)) then
    exit(true);

  if not System.SysUtils.fileExists(aOrigem) then
    exit(false);

  if not System.SysUtils.directoryExists(extractFilePath(aDestino)) then
    System.SysUtils.forceDirectories(extractFilePath(aDestino));

  result := copyFile(stringToOleStr(aOrigem), stringToOleStr(aDestino), false);
end;

function downloadFile(SourceFile, DestFile: string): boolean;
begin
  try
    result := urlDownloadToFile(nil, PChar(SourceFile), PChar(DestFile), 0, nil) = 0;
  except
    result := false;
  end;
end;

function executeFileAndWait(aFilePath: string; aParams: string = ''; aShowWindow: word = SW_SHOW): boolean;
var
  sCmdLine: string;
  siInfo: TStartupInfo;
  piProcessInfo: TProcessInformation;
begin
  sCmdLine := '"' + aFilePath + '" ' + aParams;

  fillChar(siInfo, sizeOf(siInfo), #0);

  siInfo.cb := sizeOf(siInfo);
  siInfo.dwFlags := STARTF_USESHOWWINDOW;
  siInfo.wShowWindow := aShowWindow;

  result := createProcess(
    nil,
    PChar(sCmdLine),
    nil,
    nil,
    false,
    CREATE_NEW_CONSOLE or NORMAL_PRIORITY_CLASS,
    nil,
    nil,
    siInfo,
    piProcessInfo);

  if not result then
    raise Exception.Create('Erro ao executar aplicativo ' + aFilePath + sLineBreak + sysErrorMessage(getLastError));

  waitForSingleObject(piProcessInfo.hProcess, INFINITE);

  closeHandle(piProcessInfo.hProcess);
  closeHandle(piProcessInfo.hThread);
end;

function executeFile(aFilePath: string; aParams: string = ''): boolean;
begin
  result := false;

  if not fileExists(aFilePath) then
    exit;

  result := not
    (shellExecute(mainInstance,
      'Open',
      PChar(aFilePath),
      PChar(aParams),
      PChar(extractFilePath(aFilePath)),
      SW_SHOW)
      < 31);
end;

function listFiles(aPath, aFileFilter: string; bIsExtractFileName: boolean = true): TStringList;
var
  filesArray: TStringDynArray;
  nCount: integer;
begin
  result := TStringList.Create;

  if not System.SysUtils.directoryExists(aPath) then
    exit;

  if not aFileFilter.isEmpty then
    filesArray := System.IOUtils.TDirectory.getFiles(aPath, aFileFilter)
  else
    filesArray := System.IOUtils.TDirectory.getFiles(aPath);

  for nCount := 0 to high(filesArray) do
    if bIsExtractFileName then
      result.add(extractFileName(filesArray[nCount]))
    else
      result.add(filesArray[nCount]);
end;

function selectFile(aFilter: string = ''; aDefaultPath: string = ''): string;
var
  openD: TOpenDialog;
begin
  result := '';

  openD := TOpenDialog.Create(nil);
  openD.initialDir := extractFilePath(aDefaultPath);
  openD.filter := aFilter;

  if openD.execute then
    if fileExists(openD.fileName) then
      result := openD.fileName;

  openD.free;
end;

function selectFileToSave(const title, filter, defaultExt, initialFileName, initialDir: string): string;
var
  dialogo: TSaveDialog;
begin
  dialogo := TSaveDialog.Create(nil);
  try
    dialogo.title := title;
    dialogo.filter := filter;
    dialogo.defaultExt := defaultExt;
    dialogo.fileName := initialFileName;
    dialogo.initialDir := initialDir;

    dialogo.options := [ofOverwritePrompt, ofPathMustExist, ofEnableSizing];

    if not dialogo.execute then
      exit('');

    result := expandFileName(dialogo.fileName);
  finally
    dialogo.free;
  end;
end;

end.
