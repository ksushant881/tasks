param(
    [string]$ExePath = "$env:LOCALAPPDATA\tasks-vault\bin\tasks-vault.exe"
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path $ExePath)) {
    throw "tasks-vault.exe not found at $ExePath. Build it first with: go build -ldflags `"-H=windowsgui`" -o `"$ExePath`" ./cmd/tasks-vault"
}

$taskName = "TasksVaultSync"
$action = New-ScheduledTaskAction -Execute $ExePath -Argument "sync"
$triggerInterval = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 15)
# Logon trigger and principal for the current user only: "any user" needs admin rights.
$user = "$env:USERDOMAIN\$env:USERNAME"
$triggerLogon = New-ScheduledTaskTrigger -AtLogOn -User $user
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet -Hidden -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable

$task = Register-ScheduledTask `
    -TaskName $taskName `
    -Action $action `
    -Trigger @($triggerInterval, $triggerLogon) `
    -Settings $settings `
    -Principal $principal `
    -Description "Sync Obsidian Daily Habits and Reminders with tasksd" `
    -Force `
    -ErrorAction Stop

Write-Host "Registered scheduled task '$($task.TaskName)' ($($task.State))"
Write-Host "  Action:   $ExePath sync"
Write-Host "  Triggers: Every 15 minutes + at logon (hidden)"
