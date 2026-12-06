# wf-sshguard: tiene viva la porta 22 del PC.
# Perche': il 24/10 e piu' volte il 06/12 il PC era sveglio (Sunshine e ping rispondevano)
# ma la 22 scartava le connessioni per ore, e i lavori pesanti ricadevano sul Mac.
# Cause possibili, tutte coperte qui: servizio sshd fermo o in crash (Windows di default
# non lo riavvia), avvio impostato a manuale da un aggiornamento, regola firewall
# 'WinFleet SSH' sparita, scheda tornata in profilo Pubblico.
#
#   powershell -File wf-sshguard.ps1 -Install   una volta, da amministratore: ripartenza
#                                               automatica di sshd e task SYSTEM ogni 2 minuti
#   powershell -File wf-sshguard.ps1            un giro (lo lancia il task)
# Log: C:\winfleet\sshguard.log (solo quando ripara qualcosa).
param([switch]$Install)
$ErrorActionPreference = 'SilentlyContinue'
$dir = 'C:\winfleet'; New-Item -ItemType Directory -Force $dir | Out-Null
$log = "$dir\sshguard.log"
function Note($m) { Add-Content $log ("{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m) }

if ($Install) {
    Set-Service sshd -StartupType Automatic
    # se cade: riparte dopo 5 s, 5 s, poi 30 s; il conteggio si azzera ogni giorno
    sc.exe failure sshd reset= 86400 actions= restart/5000/restart/5000/restart/30000 | Out-Null
    sc.exe failureflag sshd 1 | Out-Null
    Copy-Item $PSCommandPath "$dir\wf-sshguard.ps1" -Force
    $a = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File $dir\wf-sshguard.ps1"
    $t1 = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 2)
    $t2 = New-ScheduledTaskTrigger -AtStartup
    $s = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 1)
    Register-ScheduledTask -TaskName 'wf-sshguard' -Action $a -Trigger $t1,$t2 -Settings $s -User 'SYSTEM' -RunLevel Highest -Force | Out-Null
    Note 'installato'
    Write-Host 'wf-sshguard installato'
}

$fixed = @()
$svc = Get-Service sshd
if ($svc.StartType -ne 'Automatic') { Set-Service sshd -StartupType Automatic; $fixed += "avvio era $($svc.StartType)" }
if (-not (Get-NetFirewallRule -DisplayName 'WinFleet SSH')) {
    New-NetFirewallRule -DisplayName 'WinFleet SSH' -Direction Inbound -Action Allow -Protocol TCP -LocalPort 22 -RemoteAddress @('192.168.0.0/16','100.64.0.0/10') | Out-Null
    $fixed += 'regola firewall mancante'
}
$listen = Get-NetTCPConnection -LocalPort 22 -State Listen
if ($svc.Status -ne 'Running' -or -not $listen) {
    Restart-Service sshd -Force
    Start-Sleep 3
    $ok = [bool](Get-NetTCPConnection -LocalPort 22 -State Listen)
    $fixed += "sshd era $($svc.Status), in ascolto: $([bool]$listen) -> dopo il riavvio in ascolto: $ok"
}
if ($fixed) { Note ($fixed -join '; ') }
