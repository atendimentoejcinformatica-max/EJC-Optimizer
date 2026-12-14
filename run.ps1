# EJC Optimizer - inicializador
# Baixa a versao mais recente do EJC Optimizer e abre como administrador.
# Uso:  irm https://raw.githubusercontent.com/atendimentoejcinformatica-max/EJC-Optimizer/main/run.ps1 | iex
& {
    $ErrorActionPreference = 'Stop'
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }
    $url = 'https://raw.githubusercontent.com/atendimentoejcinformatica-max/EJC-Optimizer/main/EJC-Optimizer.ps1'
    $destino = Join-Path $env:TEMP 'EJC-Optimizer.ps1'
    try {
        Write-Host 'Baixando o EJC Optimizer...' -ForegroundColor Cyan
        $codigo = [string](Invoke-RestMethod -Uri $url -UseBasicParsing)
        [IO.File]::WriteAllText($destino, $codigo.TrimStart([char]0xFEFF), (New-Object Text.UTF8Encoding $true))
        Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$destino`""
        Write-Host 'Pronto! Clique em Sim na janela do Windows para abrir o programa.' -ForegroundColor Green
    } catch {
        Write-Host "Nao foi possivel abrir o EJC Optimizer: $($_.Exception.Message)" -ForegroundColor Red
    }
}
