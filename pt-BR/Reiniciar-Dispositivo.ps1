<#
  Reiniciar-Dispositivo.ps1
  Reinicia um dispositivo especifico (Bluetooth, USB, rede, audio...) sem reiniciar o Windows,
  e altera a porta COM de dispositivos seriais/USB-serial.
  Uso: botao direito > Executar com o PowerShell (ele pede admin sozinho)
#>

# --- 1. Garante que esta rodando como administrador ---
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    Start-Process powershell "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
    exit
}

$Host.UI.RawUI.WindowTitle = "Reiniciar Dispositivo"

function Mostrar-Cabecalho {
    Clear-Host
    Write-Host "==============================================" -ForegroundColor Cyan
    Write-Host "     REINICIAR DISPOSITIVO - sem reboot       " -ForegroundColor Cyan
    Write-Host "==============================================" -ForegroundColor Cyan
    Write-Host ""
}

# --- 2. Categorias do menu (classe do Windows de cada uma) ---
$categorias = [ordered]@{
    "1" = @{ Nome = "Bluetooth";           Classe = "Bluetooth" }
    "2" = @{ Nome = "Placa de rede";       Classe = "Net" }
    "3" = @{ Nome = "USB (controladoras)"; Classe = "USB" }
    "4" = @{ Nome = "Audio";               Classe = "AudioEndpoint","MEDIA" }
    "5" = @{ Nome = "Mouse e teclado";     Classe = "Mouse","Keyboard","HIDClass" }
    "6" = @{ Nome = "Camera";              Classe = "Camera","Image" }
    "7" = @{ Nome = "Portas COM / Serial";  Classe = "Ports" }
    "8" = @{ Nome = "Todos os dispositivos"; Classe = $null }
}

function Reiniciar-Dispositivo($disp) {
    Write-Host ""
    Write-Host "Reiniciando: $($disp.FriendlyName)" -ForegroundColor Yellow

    # Placa de rede tem comando proprio, mais limpo
    if ($disp.Class -eq "Net") {
        $nic = Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue |
               Where-Object { $_.PnPDeviceID -eq $disp.InstanceId }
        if ($nic) {
            Restart-NetAdapter -Name $nic.Name -Confirm:$false
            Write-Host "[OK] Placa '$($nic.Name)' reiniciada." -ForegroundColor Green
            return
        }
    }

    # Metodo 1: pnputil (Windows 10 2004+ / Windows 11)
    $saida = pnputil /restart-device "$($disp.InstanceId)" 2>&1
    if ($LASTEXITCODE -eq 0) {
        Write-Host "[OK] Reiniciado com pnputil." -ForegroundColor Green
        return
    }

    # Metodo 2: desabilita e habilita
    try {
        Disable-PnpDevice -InstanceId $disp.InstanceId -Confirm:$false -ErrorAction Stop
        Start-Sleep -Seconds 3
        Enable-PnpDevice  -InstanceId $disp.InstanceId -Confirm:$false -ErrorAction Stop
        Write-Host "[OK] Desabilitado e habilitado de novo." -ForegroundColor Green
    } catch {
        Write-Host "[ERRO] Nao foi possivel reiniciar: $($_.Exception.Message)" -ForegroundColor Red
    }

    # Log simples
    $log = "$env:ProgramData\ReiniciarDispositivo.log"
    "$(Get-Date -f 'yyyy-MM-dd HH:mm:ss') | $($disp.Class) | $($disp.FriendlyName) | $($disp.InstanceId)" | Add-Content $log
}


# --- Troca de porta COM ---
function Alterar-PortaCOM {
    $portas = Get-PnpDevice -PresentOnly -Class Ports -ErrorAction SilentlyContinue |
              Where-Object { $_.FriendlyName -match '\(COM\d+\)' } |
              Select-Object Status, FriendlyName, InstanceId

    if (-not $portas) { Write-Host "Nenhuma porta COM encontrada." -ForegroundColor Red; return }

    $disp = $portas | Out-GridView -Title "Selecione a porta COM a alterar e clique OK" -OutputMode Single
    if (-not $disp) { return }

    $chave = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($disp.InstanceId)\Device Parameters"
    $atual = (Get-ItemProperty $chave -Name PortName).PortName

    # Portas que ja estao em uso por outros dispositivos
    $emUso = Get-PnpDevice -Class Ports -ErrorAction SilentlyContinue | ForEach-Object {
        (Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Enum\$($_.InstanceId)\Device Parameters" -Name PortName -ErrorAction SilentlyContinue).PortName
    } | Where-Object { $_ -and $_ -ne $atual }

    Write-Host "`nPorta atual: $atual" -ForegroundColor Yellow
    if ($emUso) { Write-Host "Em uso por outros: $($emUso -join ', ')" -ForegroundColor DarkGray }
    $num = Read-Host "Nova porta (so o numero, ex: 3)"
    if ($num -notmatch '^\d+$' -or [int]$num -lt 1 -or [int]$num -gt 256) { Write-Host "Numero invalido." -ForegroundColor Red; return }
    $nova = "COM$num"

    if ($nova -eq $atual) { Write-Host "Ja esta em $nova." -ForegroundColor Green; return }
    if ($emUso -contains $nova) {
        Write-Host "$nova ja esta em uso por outro dispositivo conectado." -ForegroundColor Red
        return
    }

    # 1. Grava o novo nome da porta
    Set-ItemProperty $chave -Name PortName -Value $nova

    # 2. Atualiza a reserva de portas do Windows (COM Name Arbiter)
    $arb = "HKLM:\SYSTEM\CurrentControlSet\Control\COM Name Arbiter"
    $db  = (Get-ItemProperty $arb -Name ComDB).ComDB
    if ($db) {
        $n = [int]$num - 1
        $db[[math]::Floor($n / 8)] = $db[[math]::Floor($n / 8)] -bor (1 -shl ($n % 8))       # reserva a nova
        $v = [int]($atual -replace '\D') - 1
        if ($v -ge 0) { $db[[math]::Floor($v / 8)] = $db[[math]::Floor($v / 8)] -band (-bnot (1 -shl ($v % 8)) -band 0xFF) }  # libera a antiga
        Set-ItemProperty $arb -Name ComDB -Value ([byte[]]$db)
    }

    # 3. Reinicia o dispositivo para aplicar
    Reiniciar-Dispositivo (Get-PnpDevice -InstanceId $disp.InstanceId)

    "$(Get-Date -f 'yyyy-MM-dd HH:mm:ss') | COM | $($disp.FriendlyName) | $atual -> $nova" |
        Add-Content "$env:ProgramData\ReiniciarDispositivo.log"

    Write-Host "`n[OK] $atual -> $nova" -ForegroundColor Green
    Write-Host "Se o nome no Gerenciador de Dispositivos nao mudar, desconecte e reconecte o cabo." -ForegroundColor DarkGray
}

# --- 3. Loop do menu principal ---
do {
    Mostrar-Cabecalho
    foreach ($k in $categorias.Keys) {
        Write-Host "  [$k] $($categorias[$k].Nome)"
    }
    Write-Host "  [B] Reiniciar servico Bluetooth inteiro"
    Write-Host "  [C] Alterar porta COM de um dispositivo"
    Write-Host "  [0] Sair"
    Write-Host ""
    $op = Read-Host "Escolha"

    if ($op -eq "0") { break }

    if ($op -match '^[bB]$') {
        Restart-Service bthserv -Force
        Write-Host "[OK] Servico Bluetooth reiniciado." -ForegroundColor Green
        Read-Host "`nEnter para voltar"; continue
    }

    if ($op -match '^[cC]$') {
        Alterar-PortaCOM
        Read-Host "`nEnter para voltar"; continue
    }

    if (-not $categorias.Contains($op)) { continue }
    $cat = $categorias[$op]

    # --- 4. Lista os dispositivos da categoria ---
    $lista = if ($cat.Classe) {
        Get-PnpDevice -PresentOnly -Class $cat.Classe -ErrorAction SilentlyContinue
    } else {
        Get-PnpDevice -PresentOnly
    }
    $lista = $lista | Sort-Object FriendlyName |
             Select-Object Status, FriendlyName, Class, InstanceId

    if (-not $lista) {
        Write-Host "Nenhum dispositivo encontrado." -ForegroundColor Red
        Read-Host "`nEnter para voltar"; continue
    }

    # --- 5. Janela visual para escolher (Out-GridView) ---
    $escolhidos = $lista | Out-GridView -Title "Selecione o(s) dispositivo(s) e clique OK - $($cat.Nome)" -OutputMode Multiple

    if (-not $escolhidos) { continue }

    # Aviso para hub/controladora USB
    $criticos = $escolhidos | Where-Object { $_.FriendlyName -match 'Root Hub|Host Controller|Controlador' }
    if ($criticos) {
        Write-Host "`nATENCAO: reiniciar hub/controladora derruba TODOS os USB ligados nele (inclusive mouse/teclado)." -ForegroundColor Red
        if ((Read-Host "Continuar? (S/N)") -notmatch '^[sS]$') { continue }
    }

    foreach ($d in $escolhidos) { Reiniciar-Dispositivo $d }
    Read-Host "`nEnter para voltar ao menu"

} while ($true)
