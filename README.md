# EJC Optimizer

Otimizador gratuito para **Windows 10 e Windows 11**, do canal **EJC INFORMÁTICA**.

Remove apps que vêm de fábrica, desliga a telemetria e os anúncios, ajusta a interface e deixa o PC mais leve, tudo numa tela simples com chavinhas.

## Como usar

### Opção 1: comando rápido (recomendado)

Clique com o botão direito no botão Iniciar, abra o **Terminal** ou **Windows PowerShell**, cole o comando abaixo e aperte Enter:

```powershell
irm https://raw.githubusercontent.com/atendimentoejcinformatica-max/EJC-Optimizer/main/run.ps1 | iex
```

### Opção 2: baixar o programa (.exe)

1. Baixe o **EJC-Optimizer.exe** na página de [Releases](https://github.com/atendimentoejcinformatica-max/EJC-Optimizer/releases/latest).
2. Clique duas vezes nele.

> Se aparecer a tela azul **"O Windows protegeu o computador"**, clique em **Mais informações** e depois em **Executar assim mesmo**. Isso acontece com programas novos que ainda não têm assinatura digital paga.

Prefere sem .exe? Baixe o **EJC-Optimizer.zip**, extraia e clique duas vezes em **`Abrir EJC Optimizer.bat`**.

Nas duas opções, o Windows pergunta se o programa pode fazer alterações: clique em **Sim**. Depois marque o que quiser (ou clique em **Recomendados**) e em **Aplicar**.

Antes de mudar qualquer coisa, o app cria um **ponto de restauração** do Windows. Quase todos os ajustes têm o botão **Desfazer**. Os apps removidos voltam se você baixar de novo na Microsoft Store.

## O que ele faz

| Aba | Exemplos |
|---|---|
| **Apps** | Remove Candy Crush, Notícias, Clipchamp, Cortana, Solitaire, Copilot, apps patrocinados... (só mostra os que estão instalados) |
| **Privacidade** | Telemetria, ID de anúncios, sugestões e propagandas, Bing na pesquisa, Copilot, Recall, histórico de atividades |
| **Interface** | Menu clássico do botão direito (Win 11), remover Widgets, extensões de arquivos, barra à esquerda, modo escuro |
| **Desempenho** | Limpeza de temporários, menus mais rápidos, Game DVR, Alto Desempenho, efeitos visuais, hibernação |

Os itens marcados como **Recomendado** são seguros para a maioria das pessoas.

## Modo teste

Para abrir a tela **sem mudar nada no PC** (bom para gravar vídeo ou conhecer o app):

```powershell
powershell -ExecutionPolicy Bypass -File .\EJC-Optimizer.ps1 -Teste
```

## Aviso

Use por sua conta e risco. O app só mexe em configurações do Windows, mas é sempre bom ter backup dos seus arquivos.

Inspirado no projeto [Win11Debloat](https://github.com/Raphire/Win11Debloat), de Raphire (licença MIT). O código do EJC Optimizer foi escrito do zero.
