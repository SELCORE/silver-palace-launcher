# Launcher de Silver Palace para Mac (não oficial, experimental)

[English](../README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md) · [ไทย](README.th.md) · [Français](README.fr.md) · [Deutsch](README.de.md) · [Español](README.es.md) · [Русский](README.ru.md) · **Português (Brasil)** · [Bahasa Indonesia](README.id.md)

Um launcher que roda a versão de PC de Silver Palace em Macs com chip Apple, usando Wine e D3DMetal (Apple GPTK).
Projeto não oficial, sem relação com Elementa Games, Apple ou CodeWeavers. Qualquer risco para a sua conta do jogo é responsabilidade sua.

## Requisitos

| | |
|---|---|
| Chip | Chip Apple (M1 ou mais recente). Macs com Intel não são compatíveis |
| macOS | 14 Sonoma ou mais recente |
| Rosetta 2 | Necessário. No Terminal: `softwareupdate --install-rosetta --agree-to-license` |
| Espaço em disco | 115 GB para o jogo (requisito oficial para PC, cerca de 124 GB pela contagem do macOS) e cerca de 1 GB para o Wine. O launcher confere o espaço livre antes de baixar o jogo |
| Apple GPTK | Recomendado (veja [D3DMetal](#d3dmetal-apple-gptk) abaixo) |

## Instalação

1. Baixe `SilverPalaceLauncher.dmg` em [Releases](https://github.com/SELCORE/silver-palace-launcher/releases/latest).
2. Abra a imagem de disco e arraste **Silver Palace Launcher** para a pasta **Aplicativos**.
3. Abra pela pasta Aplicativos. O app não é notarizado, então o macOS bloqueia a primeira abertura: vá em **Ajustes do Sistema > Privacidade e Segurança** e clique uma vez em **Abrir Mesmo Assim**.

## Primeiros passos

Na primeira vez, o launcher pergunta o idioma. Você pode escolher entre os 12 idiomas do jogo e mudar depois em **Ajustes > Launcher**.

O botão grande no canto inferior direito mostra o próximo passo. É só apertar na ordem.

1. **Preparar**: baixa o Wine compilado para Silver Palace (Silver Wine) e cria o ambiente Windows.
2. **Baixar**: baixa o instalador de PC do [site oficial](https://silverpalace.elementagames.com), executa no Wine para instalar o launcher oficial e segue direto para o passo 3. Se já houver um instalador na pasta Downloads, ele usa esse, e o botão mostra **Instalar jogo**. Siga você mesmo os passos do instalador, incluindo o aceite dos termos.
3. **Baixar jogo**: o launcher oficial baixa o jogo (cerca de 42 GB) em segundo plano, com a janela escondida. O progresso aparece no cartão da esquerda.
4. **Jogar**: o launcher oficial escondido inicia o jogo. O jogo só funciona quando é iniciado pelo launcher oficial, então este launcher aperta o botão de iniciar dele por você. O login na conta é feito dentro do jogo.

As atualizações do jogo também são feitas pelo launcher oficial em segundo plano. Para ver a tela dele, aperte **Mostrar launcher**.

## D3DMetal (Apple GPTK)

Silver Palace é um jogo da Unreal Engine 5, então o motor gráfico padrão é o D3DMetal, que suporta DirectX 12. O D3DMetal não pode ser redistribuído, então você precisa baixá-lo: em [developer.apple.com](https://developer.apple.com/download/all/?q=Evaluation%20environment%20for%20Windows%20games), baixe "Evaluation environment for Windows games" com sua conta Apple e deixe na pasta Downloads; o launcher encontra e importa. Se você baixar depois, importe em **Ajustes > Gráficos**. Sem ele, o jogo inicia no modo DirectX 11 com o DXMT.

## Ajustes (⌘,)

- **Jogo**: jogo e launcher oficial instalados, verificação da pasta do jogo, DirectX (automático/DX11/DX12), argumentos do jogo
- **Wine**: o Wine em uso, winecfg, terminal do Wine, unidade C
- **Gráficos**: D3DMetal/DXMT, MetalFX, importar D3DMetal, Retina, HUD do Metal, Modo Jogo do macOS
- **Launcher**: idioma, o que fazer depois do jogo, ícone na barra de menus e atalhos, tempo de jogo, fundo, atualizações
- **Avançado**: entrada, solução de problemas, anticheat, pasta de dados, limpeza, desinstalação

A **compatibilidade com tpshell** em **Avançado > Anticheat** vem ativada por padrão. Ela entrega ao shell de proteção da Tencent substitutos para duas funções da ntdll; se o anticheat considerar isso uma adulteração, a conta pode ser banida.

## Recursos úteis

- **Ícone na barra de menus**: status e tempo de jogo de hoje, Jogar, captura de tela, forçar encerramento, relatar um problema
- **Atalhos**: ⌘⇧9 captura a janela do jogo (salva em Imagens > Silver Palace), ⌃⌥⌘G força o encerramento do jogo, do launcher oficial e do Wine
- **Enquanto você joga**: a janela do launcher vai para o Dock e volta quando o jogo fecha (dá para mudar)
- **Tempo de jogo**: hoje, últimos 7 dias e total. Fica registrado só neste Mac
- **Detecção de travamento**: avisa quando a janela do jogo fica mais de 30 segundos sem responder e, se você quiser, fecha o jogo depois de mais um minuto
- **Relatar um problema**: cria um relatório em inglês com seus dados pessoais ocultos para enviar como issue no GitHub
- **Correção de digitação**: evita que coreano, japonês ou chinês digitados no jogo se desmontem
- **Armazenamento**: mover a pasta de dados (Wine, ambiente Windows, jogo) para um SSD externo, fazer limpeza ou desinstalar

## Atualizações do launcher

Ao abrir, o launcher procura uma versão nova; se houver, mostra as novidades e se atualiza. Ele confere o checksum e a assinatura do arquivo baixado e guarda a versão anterior, que pode ser restaurada em **Ajustes > Launcher**.

## Se algo der errado

- Se a tela do jogo ficar preta ou parecer travada, clique na janela do jogo para trazê-la para a frente. Quando ela fica atrás de outras janelas, o jogo para de desenhar.
- Se continuar, envie um relatório em **Ajustes > Avançado > Relatar um problema…**
- Detalhes técnicos (linha de comando, build, runtime do Wine) estão no [README em inglês](../README.md).
