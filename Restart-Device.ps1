<#
  Restart-Device.ps1
  Restarts a specific device (Bluetooth, USB, network, audio...) without rebooting Windows,
  and changes the COM port of serial/USB-serial devices.
  Usage: right-click > Run with PowerShell (it asks for admin by itself)
#>

# --- 1. Make sure it is running as administrator ---
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    Start-Process powershell "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
    exit
}

$Host.UI.RawUI.WindowTitle = "Restart Device"

function Show-Header {
    Clear-Host
    Write-Host "==============================================" -ForegroundColor Cyan
    Write-Host "       RESTART DEVICE - no reboot needed      " -ForegroundColor Cyan
    Write-Host "==============================================" -ForegroundColor Cyan
    Write-Host ""
}

# --- 2. Menu categories (Windows device class for each) ---
$categories = [ordered]@{
    "1" = @{ Name = "Bluetooth";           Class = "Bluetooth" }
    "2" = @{ Name = "Network adapter";       Class = "Net" }
    "3" = @{ Name = "USB (controllers)"; Class = "USB" }
    "4" = @{ Name = "Audio";               Class = "AudioEndpoint","MEDIA" }
    "5" = @{ Name = "Mouse and keyboard";     Class = "Mouse","Keyboard","HIDClass" }
    "6" = @{ Name = "Camera";              Class = "Camera","Image" }
    "7" = @{ Name = "COM / Serial ports";  Class = "Ports" }
    "8" = @{ Name = "All devices"; Class = $null }
}

function Restart-Device($dev) {
    Write-Host ""
    Write-Host "Restarting: $($dev.FriendlyName)" -ForegroundColor Yellow

    # Network adapters have their own, cleaner cmdlet
    if ($dev.Class -eq "Net") {
        $nic = Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue |
               Where-Object { $_.PnPDeviceID -eq $dev.InstanceId }
        if ($nic) {
            Restart-NetAdapter -Name $nic.Name -Confirm:$false
            Write-Host "[OK] Adapter '$($nic.Name)' restarted." -ForegroundColor Green
            return
        }
    }

    # Method 1: pnputil (Windows 10 2004+ / Windows 11)
    $output = pnputil /restart-device "$($dev.InstanceId)" 2>&1
    if ($LASTEXITCODE -eq 0) {
        Write-Host "[OK] Restarted with pnputil." -ForegroundColor Green
        return
    }

    # Method 2: disable and enable
    try {
        Disable-PnpDevice -InstanceId $dev.InstanceId -Confirm:$false -ErrorAction Stop
        Start-Sleep -Seconds 3
        Enable-PnpDevice  -InstanceId $dev.InstanceId -Confirm:$false -ErrorAction Stop
        Write-Host "[OK] Disabled and enabled again." -ForegroundColor Green
    } catch {
        Write-Host "[ERROR] Could not restart: $($_.Exception.Message)" -ForegroundColor Red
    }

    # Simple log
    $log = "$env:ProgramData\RestartDevice.log"
    "$(Get-Date -f 'yyyy-MM-dd HH:mm:ss') | $($dev.Class) | $($dev.FriendlyName) | $($dev.InstanceId)" | Add-Content $log
}


# --- Change COM port ---
function Set-ComPort {
    $ports = Get-PnpDevice -PresentOnly -Class Ports -ErrorAction SilentlyContinue |
              Where-Object { $_.FriendlyName -match '\(COM\d+\)' } |
              Select-Object Status, FriendlyName, InstanceId

    if (-not $ports) { Write-Host "No COM ports found." -ForegroundColor Red; return }

    $dev = $ports | Out-GridView -Title "Select the COM port to change and click OK" -OutputMode Single
    if (-not $dev) { return }

    $key = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($dev.InstanceId)\Device Parameters"
    $current = (Get-ItemProperty $key -Name PortName).PortName

    # Ports already used by other devices
    $inUse = Get-PnpDevice -Class Ports -ErrorAction SilentlyContinue | ForEach-Object {
        (Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Enum\$($_.InstanceId)\Device Parameters" -Name PortName -ErrorAction SilentlyContinue).PortName
    } | Where-Object { $_ -and $_ -ne $current }

    Write-Host "`nCurrent port: $current" -ForegroundColor Yellow
    if ($inUse) { Write-Host "In use by others: $($inUse -join ', ')" -ForegroundColor DarkGray }
    $num = Read-Host "New port (number only, e.g. 3)"
    if ($num -notmatch '^\d+$' -or [int]$num -lt 1 -or [int]$num -gt 256) { Write-Host "Invalid number." -ForegroundColor Red; return }
    $new = "COM$num"

    if ($new -eq $current) { Write-Host "Already set to $new." -ForegroundColor Green; return }
    if ($inUse -contains $new) {
        Write-Host "$new is already used by another connected device." -ForegroundColor Red
        return
    }

    # 1. Write the new port name
    Set-ItemProperty $key -Name PortName -Value $new

    # 2. Update Windows port reservation (COM Name Arbiter)
    $arb = "HKLM:\SYSTEM\CurrentControlSet\Control\COM Name Arbiter"
    $db  = (Get-ItemProperty $arb -Name ComDB).ComDB
    if ($db) {
        $n = [int]$num - 1
        $db[[math]::Floor($n / 8)] = $db[[math]::Floor($n / 8)] -bor (1 -shl ($n % 8))       # reserve the new one
        $v = [int]($current -replace '\D') - 1
        if ($v -ge 0) { $db[[math]::Floor($v / 8)] = $db[[math]::Floor($v / 8)] -band (-bnot (1 -shl ($v % 8)) -band 0xFF) }  # release the old one
        Set-ItemProperty $arb -Name ComDB -Value ([byte[]]$db)
    }

    # 3. Restart the device to apply
    Restart-Device (Get-PnpDevice -InstanceId $dev.InstanceId)

    "$(Get-Date -f 'yyyy-MM-dd HH:mm:ss') | COM | $($dev.FriendlyName) | $current -> $new" |
        Add-Content "$env:ProgramData\RestartDevice.log"

    Write-Host "`n[OK] $current -> $new" -ForegroundColor Green
    Write-Host "If the name in Device Manager does not update, unplug and replug the cable." -ForegroundColor DarkGray
}

# --- 3. Main menu loop ---
do {
    Show-Header
    foreach ($k in $categories.Keys) {
        Write-Host "  [$k] $($categories[$k].Name)"
    }
    Write-Host "  [B] Restart the whole Bluetooth service"
    Write-Host "  [C] Change a device COM port"
    Write-Host "  [0] Exit"
    Write-Host ""
    $op = Read-Host "Choose"

    if ($op -eq "0") { break }

    if ($op -match '^[bB]$') {
        Restart-Service bthserv -Force
        Write-Host "[OK] Bluetooth service restarted." -ForegroundColor Green
        Read-Host "`nPress Enter to go back"; continue
    }

    if ($op -match '^[cC]$') {
        Set-ComPort
        Read-Host "`nPress Enter to go back"; continue
    }

    if (-not $categories.Contains($op)) { continue }
    $cat = $categories[$op]

    # --- 4. List the devices in the category ---
    $list = if ($cat.Class) {
        Get-PnpDevice -PresentOnly -Class $cat.Class -ErrorAction SilentlyContinue
    } else {
        Get-PnpDevice -PresentOnly
    }
    $list = $list | Sort-Object FriendlyName |
             Select-Object Status, FriendlyName, Class, InstanceId

    if (-not $list) {
        Write-Host "No devices found." -ForegroundColor Red
        Read-Host "`nPress Enter to go back"; continue
    }

    # --- 5. Visual picker window (Out-GridView) ---
    $selected = $list | Out-GridView -Title "Select the device(s) and click OK - $($cat.Name)" -OutputMode Multiple

    if (-not $selected) { continue }

    # Warning for USB hubs/controllers
    $critical = $selected | Where-Object { $_.FriendlyName -match 'Root Hub|Host Controller|Controlador' }
    if ($critical) {
        Write-Host "`nWARNING: restarting a hub/controller drops ALL USB devices connected to it (including mouse/keyboard)." -ForegroundColor Red
        if ((Read-Host "Continue? (Y/N)") -notmatch '^[yY]$') { continue }
    }

    foreach ($d in $selected) { Restart-Device $d }
    Read-Host "`nPress Enter to return to the menu"

} while ($true)
