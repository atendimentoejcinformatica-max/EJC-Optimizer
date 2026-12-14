<#
    EJC Optimizer - Otimizador para Windows 10 e Windows 11
    Canal EJC INFORMÁTICA

    Como usar: clique duas vezes em "Abrir EJC Optimizer.bat" (o Windows pede permissão de administrador).

    Parâmetros opcionais:
      -Teste            abre sem administrador e só SIMULA (não muda nada no PC)
      -Captura <pasta>  salva uma imagem de cada aba e fecha (para testes e thumbnail)
#>
param(
    [switch]$Teste,
    [string]$Captura
)

$Versao = '1.0'
$UrlScript = 'https://raw.githubusercontent.com/atendimentoejcinformatica-max/EJC-Optimizer/main/EJC-Optimizer.ps1'
if ($Captura) {
    $Teste = $true
    $Captura = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Captura)
}

# ================= Precisa ser Windows PowerShell 5.1 e administrador =================
$ehAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)

if ($PSVersionTable.PSEdition -eq 'Core' -and $PSCommandPath) {
    $extra = if ($Teste) { ' -Teste' } else { '' }
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"$extra"
    exit
}

if (-not $ehAdmin -and -not $Teste) {
    if ($PSCommandPath) {
        Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
        exit
    }
    # Rodando pelo comando de uma linha (irm): baixa o script e abre como administrador
    try {
        $temp = Join-Path $env:TEMP 'EJC-Optimizer.ps1'
        $codigo = [string](Invoke-RestMethod -Uri $UrlScript -UseBasicParsing)
        [IO.File]::WriteAllText($temp, $codigo.TrimStart([char]0xFEFF),(New-Object Text.UTF8Encoding $true))
        Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$temp`""
    } catch {
        Write-Host 'O EJC Optimizer precisa ser aberto como Administrador.' -ForegroundColor Yellow
        Write-Host 'Clique com o botão direito no PowerShell > "Executar como administrador" e rode o comando de novo.'
    }
    return
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# Esconde a janela preta do PowerShell (só quando aberto pelo atalho)
if ($PSCommandPath -and -not $Teste) {
    try {
        Add-Type -Name Janela -Namespace EJC -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern System.IntPtr GetConsoleWindow();
[DllImport("user32.dll")] public static extern bool ShowWindow(System.IntPtr h, int n);
'@
        $null = [EJC.Janela]::ShowWindow([EJC.Janela]::GetConsoleWindow(), 0)
    } catch { }
}

# ================= Informações do sistema =================
$build    = [Environment]::OSVersion.Version.Build
$ehWin11  = $build -ge 22000
$cv       = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$nomeWin  = if ($ehWin11) { 'Windows 11' } else { 'Windows 10' }
$versaoWin = if ($cv.DisplayVersion) { $cv.DisplayVersion } else { $cv.ReleaseId }
$edicao   = switch ($cv.EditionID) { 'Professional' { 'Pro' } 'Core' { 'Home' } 'CoreSingleLanguage' { 'Home SL' } default { $cv.EditionID } }

$script:ArquivoLog = Join-Path $env:TEMP ("EJC-Optimizer_{0}.log" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))

# ================= Funções de registro =================
function Set-Reg {
    param([string]$Caminho, [string]$Nome, $Valor, [string]$Tipo = 'DWord')
    if (-not (Test-Path $Caminho)) { New-Item -Path $Caminho -Force | Out-Null }
    New-ItemProperty -Path $Caminho -Name $Nome -Value $Valor -PropertyType $Tipo -Force | Out-Null
}
function Remove-Reg {
    param([string]$Caminho, [string]$Nome)
    if (Test-Path $Caminho) { Remove-ItemProperty -Path $Caminho -Name $Nome -Force -ErrorAction SilentlyContinue }
}
function Get-TamanhoMB {
    param([string[]]$Caminhos)
    $soma = (Get-ChildItem -Path $Caminhos -Recurse -Force -File -ErrorAction SilentlyContinue |
             Measure-Object -Property Length -Sum).Sum
    if (-not $soma) { $soma = 0 }
    [math]::Round($soma / 1MB, 1)
}

$adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
$cdmSugestoes = @('SubscribedContent-338388Enabled', 'SubscribedContent-338389Enabled', 'SubscribedContent-353694Enabled',
                  'SubscribedContent-353696Enabled', 'SubscribedContent-310093Enabled', 'SystemPaneSuggestionsEnabled',
                  'SilentInstalledAppsEnabled', 'SoftLandingEnabled', 'OemPreInstalledAppsEnabled', 'PreInstalledAppsEnabled')

# ================= Lista de ajustes =================
$script:Itens = New-Object System.Collections.Generic.List[object]

function Add-Ajuste {
    param([string]$Cat, [string]$Nome, [string]$Desc, [bool]$Rec,
          [scriptblock]$Aplicar, [scriptblock]$Desfazer,
          [switch]$So11, [switch]$So10, [switch]$Explorer)
    if ($So11 -and -not $ehWin11) { return }
    if ($So10 -and $ehWin11) { return }
    $script:Itens.Add([pscustomobject]@{
        Tipo = 'Ajuste'; Cat = $Cat; Nome = $Nome; Desc = $Desc; Rec = $Rec
        Aplicar = $Aplicar; Desfazer = $Desfazer; Explorer = [bool]$Explorer; Padrao = $null; Check = $null
    })
}

# ---------- Privacidade ----------
Add-Ajuste -Cat 'Privacidade' -Rec $true -Nome 'Desativar telemetria' `
    -Desc 'Reduz o envio de dados de uso e diagnóstico para a Microsoft e desliga o serviço de rastreamento (DiagTrack).' `
    -Aplicar {
        Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'AllowTelemetry' 0
        Set-Reg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection' 'AllowTelemetry' 0
        Stop-Service -Name DiagTrack -Force -ErrorAction SilentlyContinue
        Set-Service -Name DiagTrack -StartupType Disabled
    } -Desfazer {
        Remove-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'AllowTelemetry'
        Remove-Reg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection' 'AllowTelemetry'
        Set-Service -Name DiagTrack -StartupType Automatic
        Start-Service -Name DiagTrack -ErrorAction SilentlyContinue
    }

Add-Ajuste -Cat 'Privacidade' -Rec $true -Nome 'Desativar ID de anúncios' `
    -Desc 'Impede que os apps usem um identificador para mostrar propaganda personalizada.' `
    -Aplicar  { Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' 'Enabled' 0 } `
    -Desfazer { Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' 'Enabled' 1 }

Add-Ajuste -Cat 'Privacidade' -Rec $true -Nome 'Desativar sugestões e anúncios do Windows' `
    -Desc 'Tira propagandas do Iniciar e das Configurações e impede a instalação automática de apps patrocinados.' `
    -Aplicar {
        foreach ($v in $cdmSugestoes) { Set-Reg $cdm $v 0 }
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' 'ScoobeSystemSettingEnabled' 0
    } -Desfazer {
        foreach ($v in $cdmSugestoes) { Set-Reg $cdm $v 1 }
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' 'ScoobeSystemSettingEnabled' 1
    }

Add-Ajuste -Cat 'Privacidade' -Rec $true -Nome 'Desativar dicas na tela de bloqueio' `
    -Desc 'Remove as curiosidades, dicas e propagandas que aparecem na tela de bloqueio.' `
    -Aplicar  { Set-Reg $cdm 'RotatingLockScreenOverlayEnabled' 0; Set-Reg $cdm 'SubscribedContent-338387Enabled' 0 } `
    -Desfazer { Set-Reg $cdm 'RotatingLockScreenOverlayEnabled' 1; Set-Reg $cdm 'SubscribedContent-338387Enabled' 1 }

Add-Ajuste -Cat 'Privacidade' -Rec $true -Nome 'Desativar histórico de atividades' `
    -Desc 'O Windows para de guardar e enviar a lista do que você abre e faz no computador.' `
    -Aplicar {
        $p = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'
        Set-Reg $p 'EnableActivityFeed' 0; Set-Reg $p 'PublishUserActivities' 0; Set-Reg $p 'UploadUserActivities' 0
    } -Desfazer {
        $p = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'
        Remove-Reg $p 'EnableActivityFeed'; Remove-Reg $p 'PublishUserActivities'; Remove-Reg $p 'UploadUserActivities'
    }

Add-Ajuste -Cat 'Privacidade' -Rec $true -Nome 'Desativar experiências personalizadas' `
    -Desc 'A Microsoft deixa de usar seus dados de diagnóstico para mostrar dicas e ofertas.' `
    -Aplicar  { Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' 'TailoredExperiencesWithDiagnosticDataEnabled' 0 } `
    -Desfazer { Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' 'TailoredExperiencesWithDiagnosticDataEnabled' 1 }

Add-Ajuste -Cat 'Privacidade' -Rec $true -Explorer -Nome 'Desativar Bing na pesquisa do Iniciar' `
    -Desc 'A pesquisa do menu Iniciar passa a mostrar só arquivos e programas do seu PC, sem resultados da internet.' `
    -Aplicar {
        Set-Reg 'HKCU:\Software\Policies\Microsoft\Windows\Explorer' 'DisableSearchBoxSuggestions' 1
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'BingSearchEnabled' 0
    } -Desfazer {
        Remove-Reg 'HKCU:\Software\Policies\Microsoft\Windows\Explorer' 'DisableSearchBoxSuggestions'
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'BingSearchEnabled' 1
    }

Add-Ajuste -Cat 'Privacidade' -Rec $true -Explorer -Nome 'Desativar Copilot' `
    -Desc 'Desliga o assistente de IA Copilot e tira o botão dele da barra de tarefas.' `
    -Aplicar {
        Set-Reg 'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1
        Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1
        Set-Reg $adv 'ShowCopilotButton' 0
    } -Desfazer {
        Remove-Reg 'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot'
        Remove-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot'
        Set-Reg $adv 'ShowCopilotButton' 1
    }

Add-Ajuste -Cat 'Privacidade' -Rec $true -So11 -Nome 'Desativar Recall (capturas de tela da IA)' `
    -Desc 'Impede que o Windows tire e guarde fotos da sua tela para a busca com IA (PCs Copilot+).' `
    -Aplicar {
        Set-Reg 'HKCU:\Software\Policies\Microsoft\Windows\WindowsAI' 'DisableAIDataAnalysis' 1
        Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' 'DisableAIDataAnalysis' 1
    } -Desfazer {
        Remove-Reg 'HKCU:\Software\Policies\Microsoft\Windows\WindowsAI' 'DisableAIDataAnalysis'
        Remove-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' 'DisableAIDataAnalysis'
    }

Add-Ajuste -Cat 'Privacidade' -Rec $false -Nome 'Desativar localização' `
    -Desc 'Nenhum app consegue saber onde você está. Atenção: Mapas, Clima e "Localizar dispositivo" deixam de funcionar.' `
    -Aplicar  { Set-Reg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location' 'Value' 'Deny' 'String' } `
    -Desfazer { Set-Reg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location' 'Value' 'Allow' 'String' }

# ---------- Interface ----------
$clsidMenu = 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}'
Add-Ajuste -Cat 'Interface' -Rec $true -So11 -Explorer -Nome 'Menu do botão direito clássico' `
    -Desc 'Volta o menu completo do botão direito, sem precisar clicar em "Mostrar mais opções".' `
    -Aplicar  { New-Item -Path "$clsidMenu\InprocServer32" -Value '' -Force | Out-Null } `
    -Desfazer { Remove-Item -Path $clsidMenu -Recurse -Force -ErrorAction SilentlyContinue }

Add-Ajuste -Cat 'Interface' -Rec $true -So11 -Explorer -Nome 'Remover dicas e promoções do Iniciar' `
    -Desc 'Tira as recomendações de apps e propagandas que aparecem no menu Iniciar.' `
    -Aplicar  { Set-Reg $adv 'Start_IrisRecommendations' 0 } `
    -Desfazer { Set-Reg $adv 'Start_IrisRecommendations' 1 }

$nomeWidgets = if ($ehWin11) { 'Remover Widgets da barra de tarefas' } else { 'Remover "Notícias e interesses" da barra' }
Add-Ajuste -Cat 'Interface' -Rec $true -Explorer -Nome $nomeWidgets `
    -Desc 'Tira o painel de notícias e clima da barra de tarefas, que fica consumindo memória e internet.' `
    -Aplicar {
        if ($ehWin11) { Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests' 0 }
        else { Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds' 'EnableFeeds' 0 }
    } -Desfazer {
        Remove-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests'
        Remove-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds' 'EnableFeeds'
    }

Add-Ajuste -Cat 'Interface' -Rec $true -So10 -Explorer -Nome 'Ocultar botão da Cortana' `
    -Desc 'Remove o botão da Cortana da barra de tarefas.' `
    -Aplicar  { Set-Reg $adv 'ShowCortanaButton' 0 } `
    -Desfazer { Set-Reg $adv 'ShowCortanaButton' 1 }

Add-Ajuste -Cat 'Interface' -Rec $true -Explorer -Nome 'Mostrar extensões dos arquivos' `
    -Desc 'Mostra o final do nome dos arquivos (.pdf, .exe, .jpg). Ajuda a identificar vírus disfarçados.' `
    -Aplicar  { Set-Reg $adv 'HideFileExt' 0 } `
    -Desfazer { Set-Reg $adv 'HideFileExt' 1 }

Add-Ajuste -Cat 'Interface' -Rec $true -Explorer -Nome 'Explorador abre em "Este Computador"' `
    -Desc 'Ao abrir o Explorador de Arquivos, ele mostra direto os discos e pastas do PC.' `
    -Aplicar  { Set-Reg $adv 'LaunchTo' 1 } `
    -Desfazer { Remove-Reg $adv 'LaunchTo' }

Add-Ajuste -Cat 'Interface' -Rec $true -Nome 'Desativar atalho das Teclas de Aderência' `
    -Desc 'Acaba com a janela que aparece quando você aperta Shift 5 vezes (muito comum em jogos).' `
    -Aplicar  { Set-Reg 'HKCU:\Control Panel\Accessibility\StickyKeys' 'Flags' '506' 'String' } `
    -Desfazer { Set-Reg 'HKCU:\Control Panel\Accessibility\StickyKeys' 'Flags' '510' 'String' }

Add-Ajuste -Cat 'Interface' -Rec $false -So11 -Explorer -Nome 'Barra de tarefas alinhada à esquerda' `
    -Desc 'Coloca o botão Iniciar e os ícones no canto esquerdo, como no Windows 10.' `
    -Aplicar  { Set-Reg $adv 'TaskbarAl' 0 } `
    -Desfazer { Set-Reg $adv 'TaskbarAl' 1 }

Add-Ajuste -Cat 'Interface' -Rec $false -Explorer -Nome 'Ativar modo escuro' `
    -Desc 'Deixa o Windows e os apps com tema escuro.' `
    -Aplicar {
        $p = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
        Set-Reg $p 'AppsUseLightTheme' 0; Set-Reg $p 'SystemUsesLightTheme' 0
    } -Desfazer {
        $p = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
        Set-Reg $p 'AppsUseLightTheme' 1; Set-Reg $p 'SystemUsesLightTheme' 1
    }

Add-Ajuste -Cat 'Interface' -Rec $false -Explorer -Nome 'Mostrar arquivos ocultos' `
    -Desc 'Mostra pastas e arquivos escondidos, como a AppData.' `
    -Aplicar  { Set-Reg $adv 'Hidden' 1 } `
    -Desfazer { Set-Reg $adv 'Hidden' 2 }

Add-Ajuste -Cat 'Interface' -Rec $false -Explorer -Nome 'Pesquisa só como ícone na barra' `
    -Desc 'Troca a caixa de pesquisa grande da barra de tarefas por uma lupa, liberando espaço.' `
    -Aplicar  { Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'SearchboxTaskbarMode' 1 } `
    -Desfazer { Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'SearchboxTaskbarMode' 2 }

Add-Ajuste -Cat 'Interface' -Rec $false -Explorer -Nome 'Ocultar botão Visão de Tarefas' `
    -Desc 'Remove o botão das áreas de trabalho virtuais da barra de tarefas (Win + Tab continua funcionando).' `
    -Aplicar  { Set-Reg $adv 'ShowTaskViewButton' 0 } `
    -Desfazer { Set-Reg $adv 'ShowTaskViewButton' 1 }

# ---------- Desempenho ----------
Add-Ajuste -Cat 'Desempenho' -Rec $true -Nome 'Limpar arquivos temporários' `
    -Desc 'Apaga arquivos temporários do usuário e do Windows. Arquivos em uso são ignorados.' `
    -Aplicar {
        $pastas = @("$env:TEMP\*", "$env:SystemRoot\Temp\*")
        $antes = Get-TamanhoMB $pastas
        Remove-Item -Path $pastas -Recurse -Force -ErrorAction SilentlyContinue
        $depois = Get-TamanhoMB $pastas
        Write-Log ("    Espaço liberado: {0} MB" -f [math]::Max(0, [math]::Round($antes - $depois, 1)))
    } -Desfazer $null

Add-Ajuste -Cat 'Desempenho' -Rec $true -Nome 'Menus mais rápidos' `
    -Desc 'Diminui o tempo de espera para abrir submenus (de 400 para 100 milissegundos).' `
    -Aplicar  { Set-Reg 'HKCU:\Control Panel\Desktop' 'MenuShowDelay' '100' 'String' } `
    -Desfazer { Set-Reg 'HKCU:\Control Panel\Desktop' 'MenuShowDelay' '400' 'String' }

Add-Ajuste -Cat 'Desempenho' -Rec $true -Nome 'Desativar gravação em segundo plano (Game DVR)' `
    -Desc 'O Xbox Game Bar para de gravar os jogos o tempo todo, o que pode aumentar o FPS.' `
    -Aplicar {
        Set-Reg 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 0
        Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR' 'AllowGameDVR' 0
    } -Desfazer {
        Set-Reg 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 1
        Remove-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR' 'AllowGameDVR'
    }

Add-Ajuste -Cat 'Desempenho' -Rec $false -Nome 'Plano de energia Alto Desempenho' `
    -Desc 'O processador trabalha sempre no máximo. Bom para PC de mesa; em notebook gasta mais bateria.' `
    -Aplicar {
        $alto = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
        powercfg /setactive $alto 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) {
            $saida = powercfg -duplicatescheme $alto
            if ($saida -match '([0-9a-fA-F-]{36})') { powercfg /setactive $Matches[1] | Out-Null }
            else { throw 'Não foi possível ativar o plano Alto Desempenho neste PC.' }
        }
    } -Desfazer { powercfg /setactive 381b4222-f694-41f0-9685-ff5bb260df2e | Out-Null }

Add-Ajuste -Cat 'Desempenho' -Rec $false -Explorer -Nome 'Efeitos visuais para desempenho' `
    -Desc 'Desliga animações e sombras para deixar o PC mais leve. Vale por completo depois de sair e entrar na conta.' `
    -Aplicar {
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' 'VisualFXSetting' 2
        Set-Reg 'HKCU:\Control Panel\Desktop' 'UserPreferencesMask' ([byte[]](0x90, 0x12, 0x03, 0x80, 0x10, 0x00, 0x00, 0x00)) 'Binary'
        Set-Reg 'HKCU:\Control Panel\Desktop\WindowMetrics' 'MinAnimate' '0' 'String'
        Set-Reg $adv 'TaskbarAnimations' 0
    } -Desfazer {
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' 'VisualFXSetting' 0
        Set-Reg 'HKCU:\Control Panel\Desktop' 'UserPreferencesMask' ([byte[]](0x9E, 0x1E, 0x07, 0x80, 0x12, 0x00, 0x00, 0x00)) 'Binary'
        Set-Reg 'HKCU:\Control Panel\Desktop\WindowMetrics' 'MinAnimate' '1' 'String'
        Set-Reg $adv 'TaskbarAnimations' 1
    }

Add-Ajuste -Cat 'Desempenho' -Rec $false -Nome 'Bloquear apps em segundo plano' `
    -Desc 'Apps da Microsoft Store não rodam escondidos. Atenção: alguns param de mostrar notificações.' `
    -Aplicar {
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' 'GlobalUserDisabled' 1
        Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' 'LetAppsRunInBackground' 2
    } -Desfazer {
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' 'GlobalUserDisabled' 0
        Remove-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' 'LetAppsRunInBackground'
    }

Add-Ajuste -Cat 'Desempenho' -Rec $false -Nome 'Desativar hibernação' `
    -Desc 'Libera vários GB no disco C:. Também desliga a "Inicialização rápida" do Windows.' `
    -Aplicar  { powercfg /hibernate off | Out-Null } `
    -Desfazer { powercfg /hibernate on | Out-Null }

Add-Ajuste -Cat 'Desempenho' -Rec $false -Nome 'Limpar cache do Windows Update' `
    -Desc 'Apaga atualizações já baixadas e instaladas. Útil quando o Windows Update trava.' `
    -Aplicar {
        $pasta = "$env:SystemRoot\SoftwareDistribution\Download\*"
        $antes = Get-TamanhoMB $pasta
        Stop-Service -Name wuauserv, bits -Force -ErrorAction SilentlyContinue
        Remove-Item -Path $pasta -Recurse -Force -ErrorAction SilentlyContinue
        Start-Service -Name wuauserv, bits -ErrorAction SilentlyContinue
        $depois = Get-TamanhoMB $pasta
        Write-Log ("    Espaço liberado: {0} MB" -f [math]::Max(0, [math]::Round($antes - $depois, 1)))
    } -Desfazer $null

# ================= Apps que vêm de fábrica =================
$listaApps = @(
    @{ P = 'Microsoft.BingNews';                     N = 'Microsoft Notícias';         D = 'Feed de notícias da Microsoft';         R = $true  }
    @{ P = 'Microsoft.BingSearch';                   N = 'Pesquisa Bing';              D = 'Integração do Bing com o Windows';      R = $true  }
    @{ P = 'Microsoft.BingWeather';                  N = 'Clima';                      D = 'Previsão do tempo';                     R = $false }
    @{ P = 'Microsoft.GetHelp';                      N = 'Obter Ajuda';                D = 'Suporte da Microsoft';                  R = $true  }
    @{ P = 'Microsoft.Getstarted';                   N = 'Dicas';                      D = 'Dicas de uso do Windows';               R = $true  }
    @{ P = 'Microsoft.MicrosoftOfficeHub';           N = 'Microsoft 365 (Office)';     D = 'Atalho para assinar o Office';          R = $true  }
    @{ P = 'Microsoft.MicrosoftSolitaireCollection'; N = 'Paciência (Solitaire)';      D = 'Jogos de cartas com anúncios';          R = $true  }
    @{ P = 'Microsoft.People';                       N = 'Pessoas';                    D = 'Agenda de contatos';                    R = $true  }
    @{ P = 'Microsoft.PowerAutomateDesktop';         N = 'Power Automate';             D = 'Automação para empresas';               R = $true  }
    @{ P = 'Microsoft.WindowsFeedbackHub';           N = 'Hub de Comentários';         D = 'Enviar opiniões para a Microsoft';      R = $true  }
    @{ P = 'Microsoft.WindowsMaps';                  N = 'Mapas';                      D = 'Mapas offline';                         R = $true  }
    @{ P = 'Microsoft.ZuneVideo';                    N = 'Filmes e TV';                D = 'Player de vídeo antigo';                R = $true  }
    @{ P = 'Microsoft.Microsoft3DViewer';            N = 'Visualizador 3D';            D = 'Abre modelos 3D';                       R = $true  }
    @{ P = 'Microsoft.MixedReality.Portal';          N = 'Portal de Realidade Mista';  D = 'Para óculos de realidade virtual';      R = $true  }
    @{ P = 'Microsoft.549981C3F5F10';                N = 'Cortana';                    D = 'Assistente de voz (descontinuada)';     R = $true  }
    @{ P = 'Microsoft.SkypeApp';                     N = 'Skype';                      D = 'Encerrado pela Microsoft';              R = $true  }
    @{ P = 'Clipchamp.Clipchamp';                    N = 'Clipchamp';                  D = 'Editor de vídeo online';                R = $true  }
    @{ P = 'Microsoft.Windows.DevHome';              N = 'Dev Home';                   D = 'Painel para programadores';             R = $true  }
    @{ P = 'MicrosoftTeams';                         N = 'Teams (pessoal)';            D = 'Chat do Teams que vem no Windows';      R = $true  }
    @{ P = 'MSTeams';                                N = 'Microsoft Teams';            D = 'Teams para trabalho e escola';          R = $false }
    @{ P = 'Microsoft.Copilot';                      N = 'Copilot';                    D = 'Assistente de IA da Microsoft';         R = $true  }
    @{ P = 'Microsoft.XboxApp';                      N = 'Xbox Console Companion';     D = 'App antigo do Xbox';                    R = $true  }
    @{ P = 'Microsoft.GamingApp';                    N = 'Xbox';                       D = 'App do Xbox e Game Pass';               R = $false }
    @{ P = 'Microsoft.XboxGamingOverlay';            N = 'Xbox Game Bar';              D = 'Barra de jogos (Win + G)';              R = $false }
    @{ P = 'Microsoft.Todos';                        N = 'Microsoft To Do';            D = 'Lista de tarefas';                      R = $false }
    @{ P = 'Microsoft.MicrosoftStickyNotes';         N = 'Notas Autoadesivas';         D = 'Bloquinhos de notas na tela';           R = $false }
    @{ P = 'Microsoft.WindowsAlarms';                N = 'Alarmes e Relógio';          D = 'Despertador e cronômetro';              R = $false }
    @{ P = 'Microsoft.WindowsSoundRecorder';         N = 'Gravador de Som';            D = 'Grava áudio do microfone';              R = $false }
    @{ P = 'microsoft.windowscommunicationsapps';    N = 'Email e Calendário';         D = 'App de e-mail antigo';                  R = $false }
    @{ P = 'Microsoft.OutlookForWindows';            N = 'Outlook (novo)';             D = 'Novo app de e-mail';                    R = $false }
    @{ P = 'Microsoft.YourPhone';                    N = 'Vincular ao Celular';        D = 'Liga o celular ao PC';                  R = $false }
    @{ P = '*CandyCrush*';                           N = 'Candy Crush';                D = 'Jogo patrocinado';                      R = $true  }
    @{ P = '*BubbleWitch*';                          N = 'Bubble Witch';               D = 'Jogo patrocinado';                      R = $true  }
    @{ P = '*MarchofEmpires*';                       N = 'March of Empires';           D = 'Jogo patrocinado';                      R = $true  }
    @{ P = '*Disney*';                               N = 'Disney+';                    D = 'App patrocinado';                       R = $true  }
    @{ P = '*TikTok*';                               N = 'TikTok';                     D = 'App patrocinado';                       R = $true  }
    @{ P = '*Facebook*';                             N = 'Facebook';                   D = 'App patrocinado';                       R = $true  }
    @{ P = '*Instagram*';                            N = 'Instagram';                  D = 'App patrocinado';                       R = $true  }
    @{ P = '*LinkedIn*';                             N = 'LinkedIn';                   D = 'App patrocinado';                       R = $true  }
    @{ P = '*Twitter*';                              N = 'X (Twitter)';                D = 'App patrocinado';                       R = $true  }
    @{ P = '*PrimeVideo*';                           N = 'Prime Video';                D = 'App patrocinado';                       R = $true  }
    @{ P = '*Spotify*';                              N = 'Spotify';                    D = 'Música';                                R = $false }
    @{ P = '*Netflix*';                              N = 'Netflix';                    D = 'Filmes e séries';                       R = $false }
    @{ P = '*WhatsApp*';                             N = 'WhatsApp';                   D = 'Mensagens';                             R = $false }
)

try {
    if ($ehAdmin) { $instalados = Get-AppxPackage -AllUsers -ErrorAction Stop }
    else          { $instalados = Get-AppxPackage -ErrorAction Stop }
} catch {
    $instalados = Get-AppxPackage -ErrorAction SilentlyContinue
}
$nomesInstalados = @($instalados | ForEach-Object { $_.Name } | Sort-Object -Unique)

foreach ($a in $listaApps) {
    if (@($nomesInstalados -like $a.P).Count -gt 0) {
        $script:Itens.Add([pscustomobject]@{
            Tipo = 'App'; Cat = 'Apps'; Nome = $a.N; Desc = $a.D; Rec = $a.R
            Aplicar = $null; Desfazer = $null; Explorer = $false; Padrao = $a.P; Check = $null
        })
    }
}

function Remove-AppEJC {
    param([string]$Padrao)
    $pacotes = @(Get-AppxPackage -AllUsers -Name $Padrao -ErrorAction SilentlyContinue |
                 Sort-Object PackageFullName -Unique)
    foreach ($p in $pacotes) {
        try   { Remove-AppxPackage -Package $p.PackageFullName -AllUsers -ErrorAction Stop }
        catch { Remove-AppxPackage -Package $p.PackageFullName -ErrorAction Stop }
    }
    # Impede que o app volte para novos usuários
    Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like $Padrao } |
        ForEach-Object { Remove-AppxProvisionedPackage -Online -PackageName $_.PackageName -ErrorAction SilentlyContinue | Out-Null }
}

# ================= Tela =================
[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="EJC Optimizer" Width="1120" Height="760" MinWidth="1000" MinHeight="640"
        WindowStartupLocation="CenterScreen" Background="#111318" FontFamily="Segoe UI"
        UseLayoutRounding="True">
  <Window.Resources>
    <Style x:Key="Switch" TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Border x:Name="trilho" Width="44" Height="24" CornerRadius="12" Background="#2A2F3A" BorderBrush="#3A4150" BorderThickness="1">
              <Ellipse x:Name="bola" Width="16" Height="16" Fill="#9AA3B2" HorizontalAlignment="Left" Margin="4,0,0,0"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="trilho" Property="Background" Value="#3B82F6"/>
                <Setter TargetName="trilho" Property="BorderBrush" Value="#3B82F6"/>
                <Setter TargetName="bola" Property="Fill" Value="White"/>
                <Setter TargetName="bola" Property="HorizontalAlignment" Value="Right"/>
                <Setter TargetName="bola" Property="Margin" Value="0,0,4,0"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter TargetName="trilho" Property="Opacity" Value="0.4"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Nav" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#9AA3B2"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Margin" Value="0,0,0,4"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="bd" Background="Transparent" CornerRadius="8" Padding="12,10">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="bd" Property="Background" Value="#1E222B"/>
              </Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="bd" Property="Background" Value="#1F2E4A"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Btn" TargetType="Button">
      <Setter Property="Background" Value="#2A2F3A"/>
      <Setter Property="Foreground" Value="#E6E8EE"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Padding" Value="16,9"/>
      <Setter Property="Margin" Value="8,0,0,0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="8" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="bd" Property="Opacity" Value="0.85"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter TargetName="bd" Property="Opacity" Value="0.4"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="BtnPri" TargetType="Button" BasedOn="{StaticResource Btn}">
      <Setter Property="Background" Value="#3B82F6"/>
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Padding" Value="22,9"/>
    </Style>

    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="8"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Track x:Name="PART_Track" IsDirectionReversed="True" Orientation="{TemplateBinding Orientation}">
              <Track.Thumb>
                <Thumb>
                  <Thumb.Template>
                    <ControlTemplate TargetType="Thumb">
                      <Border Background="#3A4150" CornerRadius="4"/>
                    </ControlTemplate>
                  </Thumb.Template>
                </Thumb>
              </Track.Thumb>
            </Track>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Grid x:Name="raiz" Background="#111318">
    <Grid.ColumnDefinitions>
      <ColumnDefinition Width="230"/>
      <ColumnDefinition Width="*"/>
    </Grid.ColumnDefinitions>
    <Grid.RowDefinitions>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>

    <!-- Barra lateral -->
    <Border Grid.Column="0" Grid.RowSpan="4" Background="#171A21" Padding="16,22">
      <DockPanel>
        <StackPanel DockPanel.Dock="Bottom">
          <TextBlock Text="EJC INFORMÁTICA" Foreground="#6B7486" FontSize="11" FontWeight="SemiBold"/>
          <TextBlock x:Name="txtVersao" Foreground="#4B5263" FontSize="11" Margin="0,2,0,0"/>
        </StackPanel>
        <StackPanel>
          <StackPanel Orientation="Horizontal">
            <Border Width="42" Height="42" CornerRadius="10" Background="#3B82F6">
              <TextBlock Text="EJC" Foreground="White" FontWeight="Bold" FontSize="14" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <StackPanel Margin="12,0,0,0" VerticalAlignment="Center">
              <TextBlock Text="EJC Optimizer" Foreground="White" FontSize="17" FontWeight="SemiBold"/>
              <TextBlock Text="Otimizador do Windows" Foreground="#9AA3B2" FontSize="11.5"/>
            </StackPanel>
          </StackPanel>

          <Border Background="#1E222B" CornerRadius="8" Padding="12,10" Margin="0,22,0,22">
            <StackPanel>
              <TextBlock x:Name="txtSistema" Foreground="#E6E8EE" FontSize="13" FontWeight="SemiBold"/>
              <TextBlock x:Name="txtSistema2" Foreground="#9AA3B2" FontSize="11.5" Margin="0,2,0,0"/>
            </StackPanel>
          </Border>

          <RadioButton x:Name="navApps" Tag="Apps" GroupName="nav" Style="{StaticResource Nav}">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="&#xE71D;" FontFamily="Segoe MDL2 Assets" FontSize="15" Margin="0,2,12,0"/>
              <TextBlock Text="Apps"/>
            </StackPanel>
          </RadioButton>
          <RadioButton x:Name="navPrivacidade" Tag="Privacidade" GroupName="nav" Style="{StaticResource Nav}">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="&#xE72E;" FontFamily="Segoe MDL2 Assets" FontSize="15" Margin="0,2,12,0"/>
              <TextBlock Text="Privacidade"/>
            </StackPanel>
          </RadioButton>
          <RadioButton x:Name="navInterface" Tag="Interface" GroupName="nav" Style="{StaticResource Nav}">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="&#xE771;" FontFamily="Segoe MDL2 Assets" FontSize="15" Margin="0,2,12,0"/>
              <TextBlock Text="Interface"/>
            </StackPanel>
          </RadioButton>
          <RadioButton x:Name="navDesempenho" Tag="Desempenho" GroupName="nav" Style="{StaticResource Nav}">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="&#xE945;" FontFamily="Segoe MDL2 Assets" FontSize="15" Margin="0,2,12,0"/>
              <TextBlock Text="Desempenho"/>
            </StackPanel>
          </RadioButton>
        </StackPanel>
      </DockPanel>
    </Border>

    <!-- Cabeçalho -->
    <StackPanel Grid.Column="1" Grid.Row="0" Margin="32,26,32,12">
      <TextBlock x:Name="txtTitulo" Foreground="White" FontSize="24" FontWeight="SemiBold"/>
      <TextBlock x:Name="txtDescricao" Foreground="#9AA3B2" FontSize="13" TextWrapping="Wrap" Margin="0,4,0,0"/>
    </StackPanel>

    <!-- Lista de itens -->
    <ScrollViewer x:Name="scroll" Grid.Column="1" Grid.Row="1" Margin="32,4,22,10" Padding="0,0,10,0"
                  VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"/>

    <!-- Registro -->
    <Border Grid.Column="1" Grid.Row="2" Background="#0D0F13" CornerRadius="8" Margin="32,0,32,14" Height="110"
            BorderBrush="#2A2F3A" BorderThickness="1">
      <TextBox x:Name="txtLog" Background="Transparent" Foreground="#8B95A7" BorderThickness="0"
               FontFamily="Consolas" FontSize="12" Padding="10,8" IsReadOnly="True" TextWrapping="Wrap"
               VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"/>
    </Border>

    <!-- Barra de baixo -->
    <Border Grid.Column="1" Grid.Row="3" Background="#171A21" Padding="28,14" BorderBrush="#2A2F3A" BorderThickness="0,1,0,0">
      <DockPanel>
        <StackPanel Orientation="Horizontal" DockPanel.Dock="Left" VerticalAlignment="Center">
          <CheckBox x:Name="chkRestaurar" Style="{StaticResource Switch}" IsChecked="True" VerticalAlignment="Center"/>
          <TextBlock Text="Criar ponto de restauração" Foreground="#E6E8EE" FontSize="13" Margin="10,0,0,0" VerticalAlignment="Center"/>
        </StackPanel>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
          <Button x:Name="btnRecomendados" Content="Recomendados" Style="{StaticResource Btn}"/>
          <Button x:Name="btnLimpar" Content="Desmarcar" Style="{StaticResource Btn}"/>
          <Button x:Name="btnDesfazer" Content="Desfazer" Style="{StaticResource Btn}"/>
          <Button x:Name="btnAplicar" Content="Aplicar (0)" Style="{StaticResource BtnPri}"/>
        </StackPanel>
      </DockPanel>
    </Border>
  </Grid>
</Window>
'@

$window = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
foreach ($nome in 'txtVersao', 'txtSistema', 'txtSistema2', 'txtTitulo', 'txtDescricao', 'scroll', 'txtLog',
                  'chkRestaurar', 'btnRecomendados', 'btnLimpar', 'btnDesfazer', 'btnAplicar',
                  'navApps', 'navPrivacidade', 'navInterface', 'navDesempenho') {
    Set-Variable -Name $nome -Value $window.FindName($nome) -Scope Script
}
$navs = @($navApps, $navPrivacidade, $navInterface, $navDesempenho)

if ($Teste) { $window.Title = 'EJC Optimizer (modo teste)' }
$txtVersao.Text   = "Versão $Versao"
$txtSistema.Text  = "$nomeWin $edicao"
$txtSistema2.Text = "Versão $versaoWin  •  build $build"

# ================= Funções da tela =================
$conversor = New-Object Windows.Media.BrushConverter
function Get-Cor([string]$Hex) { $conversor.ConvertFromString($Hex) }

function Write-Log([string]$Texto) {
    $linha = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $Texto
    $txtLog.AppendText($linha + "`r`n")
    $txtLog.ScrollToEnd()
    Add-Content -Path $script:ArquivoLog -Value $linha -Encoding UTF8 -ErrorAction SilentlyContinue
    # Atualiza a tela enquanto trabalha
    $null = $window.Dispatcher.Invoke([Action] {}, [Windows.Threading.DispatcherPriority]::Background)
}

function Show-Msg([string]$Texto, [string]$Botoes = 'OK', [string]$Icone = 'Information') {
    [System.Windows.MessageBox]::Show($window, $Texto, 'EJC Optimizer', $Botoes, $Icone)
}

function New-Etiqueta([string]$Texto, [string]$Fundo, [string]$Frente) {
    $b = New-Object Windows.Controls.Border
    $b.Background = Get-Cor $Fundo
    $b.CornerRadius = New-Object Windows.CornerRadius 4
    $b.Padding = New-Object Windows.Thickness 7, 1, 7, 2
    $b.Margin = New-Object Windows.Thickness 10, 0, 0, 0
    $b.VerticalAlignment = 'Center'
    $t = New-Object Windows.Controls.TextBlock
    $t.Text = $Texto
    $t.FontSize = 10.5
    $t.FontWeight = [Windows.FontWeights]::SemiBold
    $t.Foreground = Get-Cor $Frente
    $b.Child = $t
    $b
}

function Update-Contagem {
    $n = @($script:Itens | Where-Object { $_.Check -and $_.Check.IsChecked }).Count
    $btnAplicar.Content = "Aplicar ($n)"
}

function New-Cartao($Item) {
    $b = New-Object Windows.Controls.Border
    $b.Background = Get-Cor '#1A1E26'
    $b.BorderBrush = Get-Cor '#262B36'
    $b.BorderThickness = New-Object Windows.Thickness 1
    $b.CornerRadius = New-Object Windows.CornerRadius 10
    $b.Padding = New-Object Windows.Thickness 18, 13, 16, 13
    $b.Margin = New-Object Windows.Thickness 0, 0, 8, 8

    $g = New-Object Windows.Controls.Grid
    $c1 = New-Object Windows.Controls.ColumnDefinition
    $c1.Width = New-Object Windows.GridLength 1, ([Windows.GridUnitType]::Star)
    $c2 = New-Object Windows.Controls.ColumnDefinition
    $c2.Width = [Windows.GridLength]::Auto
    $g.ColumnDefinitions.Add($c1)
    $g.ColumnDefinitions.Add($c2)

    $sp = New-Object Windows.Controls.StackPanel
    $sp.VerticalAlignment = 'Center'
    $linha = New-Object Windows.Controls.StackPanel
    $linha.Orientation = 'Horizontal'
    $t = New-Object Windows.Controls.TextBlock
    $t.Text = $Item.Nome
    $t.FontSize = 14
    $t.FontWeight = [Windows.FontWeights]::SemiBold
    $t.Foreground = Get-Cor '#E6E8EE'
    [void]$linha.Children.Add($t)
    if ($Item.Rec) { [void]$linha.Children.Add((New-Etiqueta 'Recomendado' '#14352A' '#4ADE80')) }
    if ($Item.Tipo -eq 'Ajuste' -and -not $Item.Desfazer) { [void]$linha.Children.Add((New-Etiqueta 'Sem desfazer' '#3A2A14' '#FBBF24')) }
    [void]$sp.Children.Add($linha)

    if ($Item.Desc) {
        $d = New-Object Windows.Controls.TextBlock
        $d.Text = $Item.Desc
        $d.FontSize = 12.5
        $d.Foreground = Get-Cor '#8B95A7'
        $d.TextWrapping = 'Wrap'
        $d.Margin = New-Object Windows.Thickness 0, 4, 18, 0
        [void]$sp.Children.Add($d)
    }
    [void]$g.Children.Add($sp)

    $chk = New-Object Windows.Controls.CheckBox
    $chk.Style = $window.FindResource('Switch')
    $chk.VerticalAlignment = 'Center'
    $chk.Tag = $Item
    $chk.Add_Checked({ Update-Contagem })
    $chk.Add_Unchecked({ Update-Contagem })
    [Windows.Controls.Grid]::SetColumn($chk, 1)
    [void]$g.Children.Add($chk)
    $Item.Check = $chk

    $b.Child = $g
    $b
}

# ================= Monta as abas =================
$infoCat = @{
    Apps        = @('Apps de fábrica', 'Remova programas que vêm com o Windows e você não usa. Só aparecem os que estão instalados neste PC. Para trazer de volta, é só baixar de novo na Microsoft Store.')
    Privacidade = @('Privacidade', 'Reduza o envio de dados para a Microsoft e desligue anúncios, sugestões e recursos de IA.')
    Interface   = @('Interface', 'Deixe o Windows do seu jeito. O Explorador do Windows reinicia sozinho para aplicar (a tela pisca rapidinho).')
    Desempenho  = @('Desempenho', 'Ajustes para deixar o PC mais leve e liberar espaço no disco.')
}
$paineis = @{}
foreach ($cat in 'Apps', 'Privacidade', 'Interface', 'Desempenho') {
    if ($cat -eq 'Apps') {
        $painel = New-Object Windows.Controls.Primitives.UniformGrid
        $painel.Columns = 2
    } else {
        $painel = New-Object Windows.Controls.StackPanel
    }
    $doCat = @($script:Itens | Where-Object { $_.Cat -eq $cat })
    if ($doCat.Count -eq 0) {
        $vazio = New-Object Windows.Controls.TextBlock
        $vazio.Text = 'Nenhum app desnecessário encontrado neste PC. Está tudo limpo!'
        $vazio.Foreground = Get-Cor '#9AA3B2'
        $vazio.FontSize = 14
        $painel = New-Object Windows.Controls.StackPanel
        [void]$painel.Children.Add($vazio)
    }
    foreach ($it in $doCat) { [void]$painel.Children.Add((New-Cartao $it)) }
    $paineis[$cat] = $painel
}

function Show-Categoria([string]$Cat) {
    $txtTitulo.Text = $infoCat[$Cat][0]
    $txtDescricao.Text = $infoCat[$Cat][1]
    $scroll.Content = $paineis[$Cat]
    $scroll.ScrollToTop()
}
foreach ($nav in $navs) { $nav.Add_Checked({ param($s, $e) Show-Categoria $s.Tag }) }

# ================= Execução =================
function Set-Ocupado([bool]$Sim) {
    foreach ($c in @($btnAplicar, $btnDesfazer, $btnRecomendados, $btnLimpar, $chkRestaurar)) { $c.IsEnabled = -not $Sim }
    $window.Cursor = if ($Sim) { [Windows.Input.Cursors]::Wait } else { $null }
}

function Restart-Explorer {
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
}

function New-PontoRestauracao {
    Write-Log 'Criando ponto de restauração (pode levar até 1 minuto)...'
    if ($Teste) { Write-Log '    (modo teste: pulado)'; return $true }
    try {
        Set-Reg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' 'SystemRestorePointCreationFrequency' 0
        Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction SilentlyContinue
        Checkpoint-Computer -Description ('EJC Optimizer ' + (Get-Date -Format 'dd/MM/yyyy HH:mm')) -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
        Write-Log '    OK'
        return $true
    } catch {
        Write-Log "    Não foi possível criar: $($_.Exception.Message)"
        return $false
    }
}

function Invoke-Execucao {
    param($Selecao, [string]$Modo)
    Set-Ocupado $true
    $erros = 0
    $reiniciarExplorer = $false
    try {
        Write-Log ('---------- ' + $(if ($Modo -eq 'Aplicar') { 'APLICANDO' } else { 'DESFAZENDO' }) + ' ----------')
        if ($chkRestaurar.IsChecked) {
            if (-not (New-PontoRestauracao)) {
                $r = Show-Msg "Não foi possível criar o ponto de restauração.`n`nDeseja continuar mesmo assim?" 'YesNo' 'Warning'
                if ($r -ne 'Yes') { Write-Log 'Cancelado.'; return }
            }
        }
        foreach ($it in $Selecao) {
            if ($Modo -eq 'Desfazer') {
                if ($it.Tipo -eq 'App') { Write-Log "  $($it.Nome): para trazer de volta, instale pela Microsoft Store."; continue }
                if (-not $it.Desfazer) { Write-Log "  $($it.Nome): este item não tem desfazer."; continue }
            }
            $verbo = if ($Modo -eq 'Desfazer') { 'Desfazendo' } elseif ($it.Tipo -eq 'App') { 'Removendo' } else { 'Aplicando' }
            Write-Log "${verbo}: $($it.Nome)..."
            if ($Teste) { Write-Log '    (modo teste: nada foi alterado)'; continue }
            try {
                $ErrorActionPreference = 'Stop'
                if ($it.Tipo -eq 'App')    { Remove-AppEJC $it.Padrao }
                elseif ($Modo -eq 'Aplicar') { & $it.Aplicar }
                else                       { & $it.Desfazer }
                if ($it.Explorer) { $reiniciarExplorer = $true }
                Write-Log '    OK'
            } catch {
                $erros++
                Write-Log "    ERRO: $($_.Exception.Message)"
            } finally {
                $ErrorActionPreference = 'Continue'
            }
        }
        if ($reiniciarExplorer) { Write-Log 'Reiniciando o Explorador do Windows...'; Restart-Explorer }
        Write-Log ("Concluído! Erros: {0}. Registro salvo em {1}" -f $erros, $script:ArquivoLog)
    } finally {
        Set-Ocupado $false
    }
    $fim = if ($erros -gt 0) { "Terminou com $erros erro(s). Veja os detalhes no registro na parte de baixo." }
           else { 'Pronto! Tudo foi aplicado.' }
    Show-Msg "$fim`n`nAlguns ajustes só valem por completo depois de reiniciar o computador." 'OK' 'Information' | Out-Null
}

$btnAplicar.Add_Click({
    $sel = @($script:Itens | Where-Object { $_.Check.IsChecked })
    if ($sel.Count -eq 0) { Show-Msg 'Nenhum item selecionado.' | Out-Null; return }
    $nApps = @($sel | Where-Object { $_.Tipo -eq 'App' }).Count
    $nAjustes = $sel.Count - $nApps
    $r = Show-Msg "Serão aplicados $nAjustes ajuste(s) e removido(s) $nApps app(s).`n`nDeseja continuar?" 'YesNo' 'Question'
    if ($r -eq 'Yes') { Invoke-Execucao $sel 'Aplicar' }
})

$btnDesfazer.Add_Click({
    $sel = @($script:Itens | Where-Object { $_.Check.IsChecked })
    if ($sel.Count -eq 0) { Show-Msg 'Marque os itens que você quer desfazer.' | Out-Null; return }
    $r = Show-Msg "Desfazer $($sel.Count) item(ns) marcado(s) e voltar ao padrão do Windows?" 'YesNo' 'Question'
    if ($r -eq 'Yes') { Invoke-Execucao $sel 'Desfazer' }
})

$btnRecomendados.Add_Click({ foreach ($i in $script:Itens) { $i.Check.IsChecked = $i.Rec } })
$btnLimpar.Add_Click({ foreach ($i in $script:Itens) { $i.Check.IsChecked = $false } })

# ================= Início =================
$navApps.IsChecked = $true
Write-Log "EJC Optimizer $Versao pronto. Sistema: $nomeWin $edicao $versaoWin (build $build)."
if ($Teste) { Write-Log 'MODO TESTE: nenhuma alteração será feita no computador.' }
Write-Log 'Marque o que deseja (ou clique em "Recomendados") e depois em "Aplicar".'

if ($Captura) {
    $window.WindowStartupLocation = 'Manual'
    $window.Left = -4000
    $window.Top = 0
    $window.ShowInTaskbar = $false
    $window.Add_ContentRendered({
        if (-not (Test-Path $Captura)) { New-Item -ItemType Directory -Path $Captura | Out-Null }
        foreach ($i in $script:Itens) { $i.Check.IsChecked = $i.Rec }
        foreach ($nav in $navs) {
            $nav.IsChecked = $true
            $window.UpdateLayout()
            $raiz = $window.Content
            $esc = 1.5
            $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int]($raiz.ActualWidth * $esc)), ([int]($raiz.ActualHeight * $esc)), (96 * $esc), (96 * $esc), ([Windows.Media.PixelFormats]::Pbgra32)
            $rtb.Render($raiz)
            $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
            $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb))
            $fs = [IO.File]::Create((Join-Path $Captura "tela-$($nav.Tag).png"))
            $enc.Save($fs)
            $fs.Close()
        }
        $window.Close()
    })
}

[void]$window.ShowDialog()
