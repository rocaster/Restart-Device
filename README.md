# Restart-Device

Restarts a specific device without rebooting Windows, and changes a device's COM port.

It can restart a Bluetooth device, the Bluetooth service, a network adapter, a USB controller, audio, a mouse or keyboard, a camera, or COM ports. Changing the COM port is useful for legacy software mapped to a fixed port.

A Portuguese (pt-BR) version of the script is available in the `pt-BR/` folder.

## What it does

- Menu, plus an `Out-GridView` picker with search and multi-select
- Elevates itself to administrator
- Tries `pnputil /restart-device`, then falls back to `Disable-PnpDevice` / `Enable-PnpDevice`
- Uses `Restart-NetAdapter` for network adapters
- Warns before restarting a USB root hub or host controller
- Writes a log to `C:\ProgramData\RestartDevice.log`

## How it works

```mermaid
flowchart TD
    A[Run the script] --> B{"Running as admin?"}
    B -->|No| C[Auto-elevates with UAC]
    B -->|Yes| D["Menu: Bluetooth, Network, USB, Audio, Mouse/Keyboard, Camera, COM ports, All"]
    C --> D
    D --> E[Lists only connected devices in that category]
    E --> F["Visual picker with search: select one or more"]
    F --> G{"USB hub or host controller?"}
    G -->|Yes| H["Warning: drops every device on it. Confirm?"]
    G -->|No| I{Device type}
    H --> I
    I -->|Network adapter| J[Restart-NetAdapter]
    I -->|Other| K["pnputil /restart-device"]
    K -->|fails| L["Disable, wait 3s, Enable"]
    J --> M["Green OK + log entry"]
    K --> M
    L --> M
    M --> D
```

Menu option **C** changes a device COM port:

```mermaid
flowchart TD
    A[Pick a COM device] --> B[Enter the new port number]
    B --> C{"Port in use by another device?"}
    C -->|Yes| D[Abort]
    C -->|No| E[Write PortName in the registry]
    E --> F["Update COM Name Arbiter: reserve new, release old"]
    F --> G[Restart the device]
    G --> H["Log old to new"]
```

## Requirements

- Windows 10 version 2004 or later, or Windows 11
- Windows PowerShell 5.1 (`Out-GridView` is included)
- On PowerShell 7, install the `Microsoft.PowerShell.GraphicalTools` module so `Out-GridView` is available

## Usage

Right-click `Restart-Device.ps1` and choose **Run with PowerShell**.

If Windows blocks the script:

```powershell
Unblock-File .\Restart-Device.ps1
```

## COM port

- The port number is tied to the physical USB port.
- Close the application that is using the port first.
- Device Manager may keep showing the old name until you unplug and replug the cable.

## Disclaimer

Use at your own risk. Test on a non-critical device first.

## Author

Alex (Rokay) Costa — https://github.com/rocaster
