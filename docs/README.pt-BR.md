# Launcher de Silver Palace para Mac (não oficial, experimental)

[English](../README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md) · [ไทย](README.th.md) · [Français](README.fr.md) · [Deutsch](README.de.md) · [Español](README.es.md) · [Русский](README.ru.md) · **Português (Brasil)** · [Bahasa Indonesia](README.id.md)

👉 **[Comece aqui](START.pt-BR.md)** · [Instale em 4 passos](START.pt-BR.md) · [O jogo não abre?](START.pt-BR.md#o-jogo-não-abre) · [FAQ](FAQ.pt-BR.md)

Dúvidas e problemas: entre na [comunidade do Discord](https://discord.gg/y9mxJv2ctT).

Um launcher que roda a versão de PC de Silver Palace em Macs com chip Apple, usando Wine e D3DMetal (Apple GPTK).
Projeto não oficial, sem relação com Elementa Games, Apple ou CodeWeavers. Qualquer risco para a sua conta do jogo é responsabilidade sua.

## Requisitos

| | |
|---|---|
| Chip | Chip Apple (M1 ou mais recente). Macs com Intel não são compatíveis |
| macOS | Recomendado: 27. O jogo abre no 26.6 ou posterior. No macOS 26.2 a janela do jogo nunca aparece e a memória não para de crescer ([#6](https://github.com/SELCORE/silver-palace-launcher/issues/6)); o mesmo Mac abre o jogo depois de atualizar para o macOS 27. Do 26.3 ao 26.5 não foi testado. O launcher em si abre a partir do 14 Sonoma e, abaixo do 27, sugere atualizar uma vez antes de jogar |
| Rosetta 2 | Necessário. No Terminal: `softwareupdate --install-rosetta --agree-to-license` |
| Espaço em disco | 115 GB para o jogo (requisito oficial para PC, cerca de 124 GB pela contagem do macOS) e cerca de 1 GB para o Wine. O launcher confere o espaço livre antes de baixar o jogo |
| Apple GPTK | O launcher baixa e instala o D3DMetal para você (veja [D3DMetal](#d3dmetal-apple-gptk) abaixo) |

### Especificações de Mac esperadas (estimativas)

São estimativas, não limites testados. Elas seguem os relatos da tabela [Compatibilidade com Mac](#compatibilidade-com-mac-relatos-recebidos-até-agora) abaixo, que vai ganhando números no campo e em combate conforme os relatos chegam. O jogo é um jogo de PC para Windows que roda via Wine e Rosetta 2, então um Mac precisa de mais folga do que os requisitos oficiais do Windows (mínimo GTX 1060 e 12 GB de RAM, recomendado RTX 3060 e 16 GB).

| | Mínimo (estimativa) | Recomendado (estimativa) | Testado |
|---|---|---|---|
| Chip | M1 Pro, M2 Pro, M3 ou M4 | M3 Max, M4 Pro, M5 Pro ou mais novo | M5 Pro (GPU de 16 núcleos) |
| Memória | 16 GB (com 8 GB é muito difícil jogar, um M2 teve cerca de 1 a 10 FPS segundo um relato) | 24 GB ou mais | |
| macOS | 26.6 | 27 ou mais novo | 27 |
| Espaço livre | 115 GB para o jogo + cerca de 1 GB para o Wine | O mesmo, com folga para patches | |
| Silver Wine | Leve (download de cerca de 56 MB, cerca de 1 GB a menos no disco; não é mais rápido) | Padrão | Ambos |
| Ajustes | Qualidade baixa, upscaler ligado, limite de 30 FPS | Qualidade alta, DLSS (MetalFX), 60 FPS | Tela de título em 3600x2338, qualidade alta: 60 FPS a 60 Hz (GPU cerca de 12 ms por quadro); 107-120 FPS a 120 Hz com DLSS (MetalFX). O jogo usou cerca de 2,2-2,8 GB de memória e 1,5-2,5 núcleos de CPU a 60 FPS |

### Compatibilidade com Mac (relatos recebidos até agora)

O que jogadores e o desenvolvedor viram nos próprios Macs. Uma linha por relato; um Mac que não está na tabela ainda pode funcionar.

| Mac | Chip | Memória | macOS | Gráficos | Resultado | Detalhes | Fonte |
|---|---|---|---|---|---|---|---|
| MacBook Pro (Mac17,9) | M5 Pro, 16-core GPU | 24 GB | 27.0.1 | DXMT | ✅ Dá para jogar | Partidas de 14/12 medidas com Metal HUD (cenas não anotadas, quadros limitados a 60): 50-58 FPS em média; nas partidas mais longas o pior segundo foi de 10-36 FPS. A memória do processo segundo o Metal HUD chegou a cerca de 16 GB | desenvolvedor |
| Mac17,2 | M5 | 16 GB | 27.2.1 | D3DMetal 4.0 beta 4 | ✅ Dá para jogar | O mesmo Mac da linha 26.2, depois de atualizar o macOS. Páginas web do jogo (User Center) fechavam o jogo no DX11 até a v0.3.32 | [#6](https://github.com/SELCORE/silver-palace-launcher/issues/6), [#12](https://github.com/SELCORE/silver-palace-launcher/issues/12) |
| Mac mini | M6 (as reported) | 16 GB | 27.2 | D3DMetal 4.0 beta 4 | ✅ Dá para jogar | Tela 4K em escala 1x: 3840x2160 com MetalFX desde a v0.3.21 | [#8](https://github.com/SELCORE/silver-palace-launcher/issues/8) |
| Mac16,9 | M4 Max | 64 GB | 27.2.1, 26.6.2 | DXMT, D3DMetal 3.0 | ⚠️ Dá para jogar, com um problema | A janela do jogo abre nas duas. O login só funcionou depois de trocar o navegador padrão do Safari para o Chrome | [#7](https://github.com/SELCORE/silver-palace-launcher/issues/7) |
| MacBook Pro | M5 Max, 32-core GPU | — | 27.2.1 | D3DMetal 3.0 | ⚠️ Dá para jogar, com um problema | 4K Muito alto com DLSS Qualidade: travamento da GPU numa cena de diálogo depois de uns 15 minutos. Tudo certo com MetalFX desligado e névoa e iluminação volumétricas em Médio | Reddit |
| — | M4 Pro | — | 27.2.1 | D3DMetal, DX11 | ⚠️ Dá para jogar, com um problema | A página de login do jogo ficava preta no DX11. Tudo certo com DirectX em Automático ou DX12 | Discord |
| Mac17,3 | M5 | 16 GB | 26.6.2 | DXMT | ✅ Dá para jogar | A pessoa jogou e disse que rodou liso | [#11](https://github.com/SELCORE/silver-palace-launcher/issues/11) |
| MacBook Pro 16" (MacBookPro18,1) | M1 Pro, 16-core GPU | 16 GB | 26.6.2 | D3DMetal 3.0, MetalFX | ✅ Dá para jogar | Ajustes equilibrados, upscaling ligado, 1728x1117, limite de 60 FPS: cerca de 30 FPS explorando as primeiras áreas (segundo o relato). Registro do launcher: 51 FPS em média nos primeiros 5 minutos, 41 FPS depois (GPU cerca de 23 ms por quadro), memória do jogo até 12 GB | [#15](https://github.com/SELCORE/silver-palace-launcher/issues/15) |
| Mac17,2 | M5 | 16 GB | 26.2 | DXMT, D3DMetal | ❌ A janela do jogo não abre | A memória cresce cerca de 125 MB por segundo e a janela nunca abre, nos dois motores | [#5](https://github.com/SELCORE/silver-palace-launcher/issues/5), [#6](https://github.com/SELCORE/silver-palace-launcher/issues/6) |
| Mac16,6 | M4 Max | 36 GB | 15.5 | D3DMetal 3.0 | ❌ A janela do jogo não abre | A memória cresce cerca de 100 MB por segundo até 27 GB e a janela nunca abre | [#9](https://github.com/SELCORE/silver-palace-launcher/issues/9) |

Ainda sem relatos: macOS 26.3 a 26.5, chips M1 e M2 básicos com 16 GB, e FPS e memória no campo e em combate. **Adicione o seu Mac:** ative **Ajustes > Gráficos > Metal HUD**, jogue um tempo com o jogo na frente e depois escolha **Relatar um problema > Funciona: compartilhar os resultados do meu Mac**. O relatório traz seu Mac, macOS e ajustes, além de memória, CPU e FPS de cada minuto da última partida (os primeiros 5 minutos depois que a janela abre, normalmente título e login, são contados à parte). Sem Metal HUD, só memória e CPU.

## Instalação

1. Baixe `SilverPalaceLauncher.dmg` em [Releases](https://github.com/SELCORE/silver-palace-launcher/releases/latest).
2. Abra a imagem de disco e arraste **Silver Palace Launcher** para a pasta **Aplicativos**.
3. Abra pela pasta Aplicativos. O app não é notarizado, então o macOS bloqueia a primeira abertura: vá em **Ajustes do Sistema > Privacidade e Segurança** e clique uma vez em **Abrir Mesmo Assim**.

## Primeiros passos

O launcher abre no idioma do seu Mac. Dá para escolher outro dos 12 idiomas do jogo no topo da primeira tela ou depois em **Ajustes > Geral**, junto com o idioma dos textos do jogo, se quiser.

Clique em **Instalar** uma vez. O launcher usa os ajustes recomendados para o seu Mac e faz os passos 1 a 3 em sequência. Se algo for interrompido, o botão grande no canto inferior direito mostra o próximo passo:

1. **Preparar**: baixa o Wine compilado para Silver Palace (Silver Wine, cerca de 295 MB) e cria o ambiente Windows.
2. **Baixar**: baixa o instalador de PC do [site oficial](https://silverpalace.elementagames.com), roda ele no Wine para instalar o launcher oficial e já segue para o passo 3. Siga você mesmo a janela do instalador e aceite os termos.
3. **Baixar jogo**: o launcher oficial baixa o jogo (cerca de 42 GB) em segundo plano, com a janela escondida. O progresso aparece no cartão da esquerda.
4. **Jogar**: o launcher oficial escondido abre o jogo. O jogo só roda se o launcher oficial abrir, então este launcher aperta o botão de iniciar dele por você. Se o launcher oficial ou o jogo não aparecer, ele aperta de novo depois de 5, 10 e 20 segundos. O login da conta é feito dentro do jogo.

As atualizações do jogo também são feitas pelo launcher oficial em segundo plano. Para ver a janela dele, clique em **Mostrar launcher**.

A tela principal mostra os **Avisos** e as **Notas de atualização** oficiais, seu **Tempo de jogo** neste Mac e o **FPS médio** da última partida. O fundo é a imagem do launcher oficial, e em **Ajustes > Geral** dá para trocar pelo vídeo do site oficial. Imagem e vídeo ficam salvos só neste Mac.

## D3DMetal (Apple GPTK)

Silver Palace é um jogo Unreal Engine 5 com DX11 e DX12. O motor gráfico padrão é o D3DMetal, do GPTK da Apple, que faz os dois. O DXMT só faz DX11.

- Em **Ajustes > Gráficos > Obter D3DMetal…** você aceita a licença da Apple e o launcher baixa e instala: D3DMetal 4 (GPTK 4.0 beta) no macOS 27 e a 3.0 em versões mais antigas. Ele confere o checksum e a assinatura da Apple antes de instalar.
- Se a imagem travar ou o jogo não abrir com a 4.0 beta, troque para a 3.0 no mesmo lugar.
- Você também pode baixar "Evaluation environment for Windows games" em developer.apple.com e importar.
- Sem D3DMetal, o jogo abre em modo DX11 com o DXMT.

## Ajustes (⌘,)

Abas do dia a dia:

- **Geral**: idioma, o que acontece depois do jogo, janela do launcher e ícone da barra de menus, vídeo de fundo, atualizações do launcher e voltar versão, atalhos
- **Gráficos**: motor gráfico (D3DMetal/DXMT), DirectX, obter D3DMetal, MetalFX (DLSS), níveis gráficos do jogo (**Silencioso**, **Equilibrado**, **Desempenho**) com backup, silencioso na bateria, Retina, Metal HUD, limite de quadros DX11, taxa de atualização do monitor
- **Jogo**: jogo instalado e launcher oficial, importar pasta do jogo, pasta de dados (mover para disco externo), limpeza, digitação de texto, controle

Abas **Para solução de problemas** (normalmente não precisa mexer):

- **Avançado**: Modo para Macs mais fracos, fechar automaticamente jogo travado, log de diagnóstico, reparar launcher, relatar problema, verificação, Wine (padrão/leve), procurar o jogo, cache de shaders, variáveis de ambiente e proxy, início do jogo e launcher oficial, Modo de Jogo do macOS, limite de memória gráfica em Macs de 16 GB, apagar logs automaticamente, desinstalar
- **Experimental**: recursos pouco testados ou que podem levar a banimento da conta: compatibilidade tpshell, Metal 4, ray tracing, geração de quadros FSR via MetalFX, Wine arm64 (sem Rosetta), troca de conta. Só ative se souber o que eles fazem.

## Recursos úteis

- **Ícone da barra de menus**: status e tempo de jogo de hoje, jogar, captura de tela, forçar encerramento, relatar problema. Com o ícone ligado, fechar a janela deixa o launcher na barra de menus
- **Atalhos** (com o jogo na frente): ⌘⇧9 captura a janela do jogo (salva em Imagens > Silver Palace), ⌃⌥⌘G força o encerramento do jogo, do launcher oficial e do Wine
- **Durante o jogo**: a janela do launcher vai para o Dock e volta quando o jogo termina (dá para mudar)
- **Tempo de jogo**: hoje, últimos 7 dias e total. Guardado só neste Mac
- **Níveis gráficos do jogo**: mudam só o limite de quadros e a qualidade no arquivo de configuração do jogo. A configuração anterior é salva, e depois de abrir no "silencioso" na bateria ela volta quando você liga o Mac na tomada
- **Detecção de travamento**: avisa se a janela do jogo ficar mais de 30 segundos sem responder e, se você quiser, fecha o jogo um minuto depois
- **Guarda de memória**: se, antes de a janela do jogo aparecer, os processos do Wine passarem de 70% da memória do Mac (40% com pressão de memória crítica), ele salva um relatório de memória e fecha o jogo. Um jogo cuja janela já apareceu nunca é fechado por causa de memória
- **Gestão do launcher oficial**: enquanto a janela do launcher está aberta, o launcher oficial é iniciado escondido antes e pausado, então o jogo abre mais rápido. Dois minutos depois de a janela do jogo aparecer, o launcher oficial é fechado, porque senão ele ocupa um núcleo da CPU o tempo todo (**Avançado > Início do jogo e launcher oficial**)
- **Ícones dos botões do controle**: o jogo também vê o DualSense como controle de Xbox. Escolha PlayStation em **Jogo > Controle** para ver os ícones do PS5
- **Páginas web dentro do jogo**: para a central do usuário ou a janela de login não fecharem o jogo, a aceleração por GPU dessas páginas é desligada no arquivo de configuração do jogo (Engine.ini). Os arquivos do jogo não são alterados
- **Correção de digitação**: impede que caracteres coreanos, japoneses e chineses se desmontem dentro do jogo
- **Modo de Jogo do macOS**: pode ficar ligado enquanto você joga (precisa do `gamepolicyctl`, que vem com o Xcode)
- **Armazenamento**: mover a pasta de dados (Wine, ambiente Windows, jogo) para um SSD externo, limpar logs e arquivos temporários, ou desinstalar tudo com ou sem o jogo

## Silver Wine

O launcher usa um único Wine, compilado para Silver Palace (código do CrossOver 26.3 + DXMT, com os patches do ACE). Quando sai uma versão nova, o launcher troca no lugar assim que o jogo e o launcher oficial estiverem fechados. Em **Avançado > Wine** você escolhe entre a versão padrão e a leve (download menor e menos espaço em disco). O Wine arm64, que roda sem Rosetta, é uma versão de teste em **Experimental** (macOS 27 ou mais novo).

## Atualizações do launcher

O launcher procura uma versão nova ao abrir e a cada 30 minutos. Com **Ajustes > Geral > Atualizar o launcher automaticamente** ligado (padrão), ele baixa antes e instala com a janela fechada ou quando você sai. Atualizações pequenas (0.4.5 → 0.4.6) entram sem aviso e as mudanças ficam na [página de versões](https://github.com/SELCORE/silver-palace-launcher/releases). Nas grandes aparece um aviso com **Atualizar** e **Ver novidades**. Se você estiver jogando, iniciando o jogo ou baixando, ele espera. Ele confere o checksum e a assinatura do arquivo e guarda a versão anterior, para você poder voltar em **Ajustes > Geral**. As atualizações do jogo são feitas pelo launcher oficial.

## Se algo der errado

- Se a tela do jogo estiver preta ou parecer travada, clique na janela do jogo para trazê-la para a frente. Coberta por outras janelas, ela para de desenhar.
- **Avançado > Verificação > Verificar tudo** verifica Wine, ambiente Windows, arquivos do jogo, espaço livre, launcher oficial e conexão com a internet sem mudar nada, e mostra um botão de correção quando dá.
- Se não resolver, tente **Avançado > Reparar launcher**. Ele fecha os processos do Wine que sobraram e arruma de novo o Wine, o ambiente Windows e os arquivos gráficos (sem mexer nos arquivos do jogo).
- Se o jogo travar em cenas ou os gráficos aparecerem quebrados, ligue **Avançado > Modo para Macs mais fracos**.
- Se ainda não funcionar, envie por **Relatar um problema…** um relatório em inglês, sem dados pessoais, como issue no GitHub. A descrição pode ser em português. Se estiver tudo funcionando, conte pra gente com **Funciona: compartilhar os resultados do meu Mac**.
- Perguntas frequentes: [FAQ](FAQ.pt-BR.md). Detalhes técnicos (linha de comando, build, runtime do Wine): [README em inglês](../README.md).
