$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    $compiler = Join-Path $env:WINDIR 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
    & $compiler /nologo /nowarn:0649 /target:winexe /out:JobApp-Candidate.exe /r:System.Web.Extensions.dll Monitor.cs Usage.cs Priority.cs Dates.cs
    if ($LASTEXITCODE -ne 0) { throw 'Monitor compilation failed' }
    $process = Start-Process -FilePath "$PSScriptRoot/JobApp-Candidate.exe" -ArgumentList verify -PassThru -WindowStyle Hidden
    if (!$process.WaitForExit(30000) -or $process.ExitCode -ne 0) { throw 'Monitor verification failed' }
    Get-Content verified.txt
} finally {
    Pop-Location
}
