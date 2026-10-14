# Project Zeus: workern som Windows-uppgift. Startas av install-tjanst.bat
# (och uninstall-tjanst.bat med -Avinstallera). Workern startar vid uppstart,
# även innan någon loggat in, och startas om när processen dör:
#   - run-worker-loop.bat startar om Python efter 60 s,
#   - dör hela uppgiften startar Windows om den efter 1 minut (RestartCount),
#   - och en vakt var 5:e minut startar den om den inte kör (IgnoreNew gör
#     att det aldrig blir två; worker.lock är den sista spärren).
# Lösenordet frågas i Windows egen dialog och lagras bara av
# Aktivitetsschemaläggaren. Det skrivs aldrig till fil, logg eller chatt.
param(
  [string]$Anvandare = "$env:USERDOMAIN\$env:USERNAME",
  [string]$AppData = $env:APPDATA,
  [switch]$Avinstallera
)
$ErrorActionPreference = 'Stop'
$TaskName = 'Project Zeus worker'
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path

function Ar-Admin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Ar-Admin)) {
  $argv = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"",
            '-Anvandare', "`"$Anvandare`"", '-AppData', "`"$AppData`"")
  if ($Avinstallera) { $argv += '-Avinstallera' }
  Write-Host 'Windows frågar nu om administratörsbehörighet (krävs för start vid uppstart).'
  Start-Process powershell.exe -Verb RunAs -ArgumentList $argv
  exit
}

function Stoppa-Workers {
  Get-CimInstance Win32_Process -Filter "Name='cmd.exe'" |
    Where-Object { $_.CommandLine -match 'run-worker-loop|start-worker' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  Get-CimInstance Win32_Process -Filter "Name='python.exe' OR Name='pythonw.exe'" |
    Where-Object { $_.CommandLine -like '*worker_v1_2.py*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}

function Ta-Bort-Uppgiften {
  if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
    Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
  }
}

function Worker-Kor {
  @(Get-CimInstance Win32_Process -Filter "Name='python.exe' OR Name='pythonw.exe'" |
    Where-Object { $_.CommandLine -like '*worker_v1_2.py*' }).Count
}

try {
  Write-Host "Project Zeus worker: $(if ($Avinstallera) { 'avinstallerar' } else { 'installerar' }) för $Anvandare"
  Ta-Bort-Uppgiften
  Stoppa-Workers

  # Den gamla autostarten vid inloggning ersätts av uppgiften.
  $gammal = Join-Path $AppData 'Microsoft\Windows\Start Menu\Programs\Startup\ProjectZeusWorker.bat'
  if (Test-Path $gammal) { Remove-Item $gammal -Force; Write-Host 'Gamla autostarten borttagen.' }

  if ($Avinstallera) {
    Write-Host 'Klart. Workern körs inte längre automatiskt. Starta den för hand med start-worker.bat.'
    return
  }

  New-Item -ItemType Directory -Force -Path (Join-Path $Root 'logs') | Out-Null
  $kommando = "/c set PYTHONUNBUFFERED=1&& cd /d `"$Root`" && call run-worker-loop.bat >> logs\worker-konsol.log 2>&1"
  $action = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument $kommando -WorkingDirectory $Root
  $vakt = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 5)
  $triggers = @((New-ScheduledTaskTrigger -AtStartup), (New-ScheduledTaskTrigger -AtLogOn -User $Anvandare), $vakt)
  $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -RestartCount 999 `
    -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit ([TimeSpan]::Zero) `
    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -DontStopOnIdleEnd

  $utanInloggning = $true
  $cred = Get-Credential -UserName $Anvandare -Message 'Ditt Windows-lösenord, så att workern kan köra även när du inte är inloggad. Det lagras bara av Windows Aktivitetsschemaläggare.'
  try {
    if ($null -eq $cred) { throw 'inget lösenord angivet' }
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $triggers -Settings $settings `
      -User $Anvandare -Password $cred.GetNetworkCredential().Password -RunLevel Limited | Out-Null
  } catch {
    $utanInloggning = $false
    Write-Warning "Kunde inte registrera med lösenord ($($_.Exception.Message))."
    Write-Warning 'Faller tillbaka till: workern kör när du är inloggad (startas om när den dör).'
    $principal = New-ScheduledTaskPrincipal -UserId $Anvandare -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $triggers -Settings $settings `
      -Principal $principal | Out-Null
  } finally {
    $cred = $null
  }

  Start-ScheduledTask -TaskName $TaskName
  Write-Host 'Uppgiften är startad. Väntar 30 sekunder på workern...'
  Start-Sleep -Seconds 30
  $n = Worker-Kor
  if ($n -eq 1) {
    Write-Host 'OK: exakt en worker kör.' -ForegroundColor Green
  } else {
    Write-Warning "Antal worker-processer: $n (väntat 1). Se logs\worker-konsol.log."
  }
  if ($utanInloggning) {
    Write-Host 'Workern startar nu vid uppstart, även utan inloggning, och startas om när den dör.'
  } else {
    Write-Host 'Workern startar vid inloggning och startas om när den dör (inte före inloggning).'
  }
  Write-Host 'Konsolutskriften hamnar i logs\worker-konsol.log. Claude läser den via driftkommandot status.'
} catch {
  Write-Warning "Något gick fel: $($_.Exception.Message)"
} finally {
  Read-Host 'Tryck Enter för att stänga'
}
