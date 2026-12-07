# Restart-Device

Restarts a specific device without rebooting Windows, and changes a device's COM port.

It can restart a Bluetooth device, the Bluetooth service, a network adapter, a USB controller, audio, a mouse or keyboard, a camera, or COM ports. Changing the COM port is useful for legacy software mapped to a fixed port.

## What it does

- Menu, plus an `Out-GridView` picker with search and multi-select
- Elevates itself to administrator
- Tries `pnputil /restart-device`, then falls back to `Disable-PnpDevice` / `Enable-PnpDevice`
- Uses `Restart-NetAdapter` for network adapters
- Warns before restarting a USB root hub or host controller
- Writes a log to `C:\ProgramData\RestartDevice.log`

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

## Português

Reinicia um dispositivo específico sem reiniciar o Windows, e altera a porta COM de um dispositivo.

Serve para um dispositivo Bluetooth, o serviço Bluetooth, uma placa de rede, uma controladora USB, áudio, mouse ou teclado, câmera e portas COM. Trocar a porta COM é útil para sistemas legados mapeados a uma porta fixa.

### O que faz

- Menu e seletor `Out-GridView` com busca e seleção múltipla
- Eleva sozinho para administrador
- Tenta `pnputil /restart-device` e, se falhar, usa `Disable-PnpDevice` / `Enable-PnpDevice`
- Usa `Restart-NetAdapter` para placas de rede
- Avisa antes de reiniciar um hub raiz USB ou uma controladora de host
- Grava um log em `C:\ProgramData\ReiniciarDispositivo.log`

### Requisitos

- Windows 10 versão 2004 ou posterior, ou Windows 11
- Windows PowerShell 5.1 (`Out-GridView` já incluso)
- No PowerShell 7, instale o módulo `Microsoft.PowerShell.GraphicalTools` para ter o `Out-GridView`

### Uso

Clique com o botão direito em `pt-BR/Reiniciar-Dispositivo.ps1` e escolha **Executar com o PowerShell**.

Se o Windows bloquear o script:

```powershell
Unblock-File .\pt-BR\Reiniciar-Dispositivo.ps1
```

### Porta COM

- O número da porta está ligado à porta USB física.
- Feche antes o programa que está usando a porta.
- O Gerenciador de Dispositivos pode mostrar o nome antigo até desconectar e reconectar o cabo.

### Aviso

Use por sua conta e risco. Teste primeiro em um dispositivo que não seja crítico.

### Autor

Alex (Rokay) Costa — https://github.com/rocaster
