# Silver Palace Launcher para Mac: perguntas frequentes

[English](FAQ.en.md) · [한국어](FAQ.ko.md) · [日本語](FAQ.ja.md) · [简体中文](FAQ.zh-Hans.md) · [繁體中文](FAQ.zh-Hant.md) · [ไทย](FAQ.th.md) · [Français](FAQ.fr.md) · [Deutsch](FAQ.de.md) · [Español](FAQ.es.md) · [Русский](FAQ.ru.md) · **Português (Brasil)** · [Bahasa Indonesia](FAQ.id.md)

Problemas comuns, o que fazer e qual ajuste usar. Os ajustes têm cinco abas: **Geral**, **Gráficos** e **Jogo** para o dia a dia, **Avançado** e **Experimental** para resolver problemas. Se nada aqui ajudar, mande um relatório pelo launcher ou pergunte no [Discord](https://discord.gg/y9mxJv2ctT).

## Instalação e download

### 1. O macOS não deixa abrir o app na primeira vez

Abra pela pasta Aplicativos. O app não é notarizado, então o macOS bloqueia a primeira abertura: vá em **Ajustes do Sistema > Privacidade e Segurança** e clique em **Abrir Mesmo Assim** uma vez.

### 2. O download trava em “Verificando o instalador oficial”

Em algumas redes o servidor oficial não responde. O launcher espera no máximo 45 segundos por tentativa e depois baixa o instalador direto do CDN oficial, então atualize o launcher primeiro. Continua travado? Baixe você mesmo o instalador de PC no site oficial e escolha com **Jogo > Instalar pelo instalador…**.

### 3. Primeira instalação: o que acontece quando o launcher oficial abre?

Numa instalação nova, o launcher aperta para você o botão de download do launcher oficial. Se isso não acontecer (por exemplo, outra janela aparece antes), a janela do launcher oficial fica aberta para você apertar. O progresso aparece na tela principal nos dois casos.

### 4. Aparece “Download parado” enquanto o launcher oficial mostra “Instalando” (ex.: parado em 44,1 GB)

O download terminou e o launcher oficial está descompactando. A pasta não cresce nessa etapa, por isso versões antigas achavam que tinha travado. Agora aparece “Descompactando arquivos do jogo”. Não aperte **Retomar**, só espere e deixe espaço livre suficiente para descompactar.

### 5. Instalando num disco externo, o instalador diz `Storage available: -1B`

Corrigido no Silver Wine sp12. Confira a versão em **Avançado** > Wine. Mantenha a pasta de instalação padrão `C:\Program Files\SilverPalaceLauncherGlobal`: ela fica no disco onde estão os dados do launcher, então acaba no disco externo de qualquer jeito.

### 6. Quero o jogo em outro disco

Use **Jogo > Mover para outro disco…**. Ele move os dados do launcher (Wine, o ambiente Windows e o jogo) e confere o espaço livre antes. Se esse disco for desconectado, o launcher diz qual disco conectar de volta.

### 7. O jogo está instalado, mas o launcher quer baixar de novo (uns 123 GB)

O launcher perdeu o jogo de vista. Enquanto está aberto, procura de novo a cada 30 segundos; para procurar agora, aperte **Avançado > Encontrar e verificar o jogo > Procurar novamente**. Se ainda não achar, use **Avançado > Encontrar e verificar o jogo > Escolher executáveis manualmente**, ou **Jogo > Importar pasta do jogo…** se a pasta do jogo estiver em outro lugar. Mande um relatório antes de baixar 123 GB de novo. ([#11](https://github.com/SELCORE/silver-palace-launcher/issues/11))

### 8. Como verifico ou reparo os arquivos do jogo?

O launcher nunca mexe nos arquivos do jogo. Baixar, aplicar patch e reparar é trabalho do launcher oficial; para vê-lo, aperte **Mostrar launcher** na tela principal.

### 9. O launcher pode pré-baixar a próxima atualização?

Ainda não. O launcher oficial do Silver Palace nunca ofereceu pré-download até agora. Quando oferecer, o launcher vai se encaixar nisso. Os patches em si baixam sozinhos, veja **Avançado > Início do jogo e launcher oficial > Procurar patches do jogo automaticamente**.

## Abrir e fechar

### 10. Apertar Jogar não faz nada, e Show Launcher diz “no Qt platform plugin could be initialized”

O launcher oficial perdeu um arquivo (d3d9.dll) depois de trocar de motor. Agora ele volta sozinho quando você aperta Jogar. Se ainda acontecer, aperte **Avançado > Solução de problemas > Reparar launcher**. Ele fecha os processos do Wine que sobraram e refaz o Wine, o ambiente Windows e os arquivos gráficos; os arquivos do jogo não são tocados.

### 11. A janela do jogo nunca aparece e a memória só sobe

Acontece no macOS 26.2 e anteriores (no 15 também). Atualizar para o macOS 27 resolveu para todo mundo que tentou. O monitor de memória do launcher (sempre ligado) para o jogo antes que ele coma toda a memória.

### 12. O jogo travou, ou o Wine continua rodando depois de sair

Aperte o botão vermelho **Forçar encerramento** na tela principal, ou ⌃⌥⌘G de qualquer lugar (**Forçar encerramento do jogo**). Ele fecha o jogo, o launcher oficial escondido e todos os processos do Wine que sobraram deste launcher, mesmo quando o próprio Wine travou. Outros apps (CrossOver, Whisky, …) não são tocados. Para fazer isso sozinho, ligue **Avançado > Solução de problemas > Fechar automaticamente o jogo travado**: se o jogo estiver na frente e sem responder por 30 s, ele espera mais um minuto e fecha.

### 13. O jogo pode abrir assim que eu abro o launcher?

Pode, ligue **Geral > Iniciar o jogo ao abrir o launcher**. Para abrir mais rápido, deixe **Avançado > Início do jogo e launcher oficial > Abrir o launcher oficial antes, ao abrir este launcher** ligado: o launcher oficial abre escondido, procura atualizações e depois descansa sem usar CPU. Não tem como pular o launcher oficial: o jogo só aceita ser aberto por ele.

### 14. Jogar falha de vez em quando

**Avançado > Início do jogo e launcher oficial > Tentar de novo se Jogar falhar** aperta de novo até três vezes (depois de 5, 10 e 20 s).

### 15. A tela do jogo está preta ou parece travada

Clique na janela do jogo para trazê-la para frente. Quando outras janelas cobrem, o jogo para de desenhar.

### 16. Abrir o User Center mostra um “fatal error” e o jogo fecha

As páginas web do jogo usam um navegador embutido que não consegue usar a GPU no Wine. O launcher coloca `r.CEFGPUAcceleration=0` no Engine.ini antes de cada abertura, então é só atualizar. ([#12](https://github.com/SELCORE/silver-palace-launcher/issues/12))

### 17. Modo Jogo do macOS

**Avançado > Início do jogo e launcher oficial > Ativar o Modo de Jogo do macOS enquanto joga** força o Modo Jogo enquanto você joga e volta ao normal depois. Precisa do Xcode instalado (usa o gamepolicyctl do Xcode).

## Login e contas

### 18. O login termina em “Authentication failed”

O login abre no seu navegador padrão. Com o Safari como padrão falhou para algumas pessoas; colocar o Chrome ou outro navegador como padrão resolveu.

### 19. A janela de login dentro do jogo fica preta

É o DX11. Coloque **Gráficos > Motor gráfico** > DirectX em **Automático** ou DX12.

### 20. O login falha com o erro -21001, ou a página de login fica carregando

O jogo não alcança os servidores de configuração ou de login. Jogadores de Windows também têm isso, então é a rede, não o Wine. Veja se `login.elementagames.com` abre no navegador e tente outra rede (o roteador do celular funcionou para um jogador) ou uma VPN para Singapura ou Japão. Se você usa proxy, coloque em **Avançado > Variáveis de ambiente > Proxy** como `host:porta` ou `socks5://host:porta`. Ele é passado para o launcher oficial, o jogo e a página de login, mas ainda não confirmamos quais deles usam de verdade. Deixe vazio para desligar.

### 21. Jogo com várias contas. Dá para trocar rápido?

Tem uma opção experimental: ligue **Experimental > Contas > Troca de conta**. Faça login no jogo, feche o jogo e aperte **Salvar login atual**. Depois escolha uma conta e aperte **Usar esta**. O estado antes da troca fica guardado como “anterior”. **Leia o aviso:** isso copia os arquivos de login e os valores de registro do jogo, e se a empresa considerar isso compartilhamento de conta, sua conta pode ser banida. As contas salvas ficam só neste Mac (nunca vão em relatórios ou exportações). Só dá para trocar entre contas salvas com o mesmo tipo de Wine. Se depois da troca o jogo pedir login de novo, faça login e salve essa conta de novo.

## Imagem e gráficos

### 22. Qual motor eu uso?

**Gráficos > Motor gráfico > Motor**: D3DMetal (padrão) roda DX11 e DX12 e tem MetalFX. DXMT só roda DX11 e tem alguns bugs conhecidos. Se o D3DMetal 4.0 beta travar ou não abrir, troque para 3.0 na mesma seção.

### 23. A imagem fica lavada, clara demais e cinza

É a saída HDR do jogo. O launcher desliga o HDR antes de cada abertura, então feche e abra de novo pelo launcher. Continua lavada? Use D3DMetal.

### 24. Pontos pretos ou buracos em árvores, cabelo, pilares

Problema conhecido do DXMT. Coloque o motor em D3DMetal. ([#10](https://github.com/SELCORE/silver-palace-launcher/issues/10))

### 25. Num monitor 4K o jogo renderiza em 8K

Desligue **Gráficos > Tela > Resolução Retina (mais nítida, porém mais pesada)**. Ele desliga sozinho quando a escala do macOS é 1x.

### 26. O jogo congela de vez (travamento de GPU), às vezes com o aviso “Desligar Metal 4”

Todos os travamentos de GPU que vimos até agora foram com Metal 4. Agora vem desligado; se você ligou, desligue **Experimental > Gráficos > Renderizar com Metal 4** ou aperte **Desligar o Metal 4** no aviso. Se ainda travar em cenas pesadas, desligue também **Gráficos > Motor gráfico > Upscaler MetalFX (DLSS)** e baixe a névoa volumétrica e a iluminação no jogo.

### 27. Trava nas cutscenes, gráficos quebrados ou Mac mais fraco

Tente primeiro **Avançado > Solução de problemas > Modo para Macs mais fracos**. Um interruptor só desliga Metal 4, MetalFX, ray tracing e geração de quadros FSR, reduz a memória gráfica, coloca os gráficos do jogo em **Silencioso** e escolhe o Wine leve se estiver pronto. Desligar devolve exatamente o que você tinha.

### 28. Dá para limitar o FPS no DX11?

Dá, **Gráficos > Tela > Limite de quadros DX11** (30/40/60/90/120 ou Automático). Só funciona com DXMT (e no Wine arm64). O automático divide a taxa de atualização por igual: 120 Hz → 60, 144 Hz → 72. É separado do limite dentro do jogo.

### 29. Como vejo o FPS?

Ligue **Gráficos > Tela > Metal HUD (mostra FPS e tempo de GPU)**.

### 30. As primeiras partidas engasgam muito

O motor gráfico está montando o cache de shaders. Passa depois de algumas partidas e sobrevive a reinstalar o launcher e o Wine. Em **Avançado > Cache de shaders** você pode fazer **Fazer backup** (ficam dois) e **Restaurar backup** se uma atualização do macOS ou do D3DMetal apagou o cache. **Exportar…** / **Importar…** levam para outro Mac; só é usado se a geração da GPU e a versão do D3DMetal baterem, o nome do arquivo mostra a versão do jogo e o chip.

### 31. Ray tracing no jogo?

Experimental: **Experimental > Gráficos > Ray tracing**. O jogo só mostra a opção em placas NVIDIA topo de linha, então o launcher diz ao jogo que este Mac é uma NVIDIA RTX 5090. É bem pesado e o antitrapaça (ACE) pode não gostar, então há risco de banimento. Só D3DMetal.

### 32. Geração de quadros FSR com MetalFX?

Experimental: **Experimental > Gráficos > Geração de quadros FSR via MetalFX (experimental)**. O MetalFX da Apple cria os quadros extras. Precisa do upscaler MetalFX ligado. O jogo usa o arquivo do launcher em vez do assinado pela AMD, e o ACE pode marcar isso: risco de banimento.

## Controles, digitação e som

### 33. O controle não é detectado, ou os botões ficam doidos

Confira em **Avançado** > Wine se o Silver Wine é sp11 ou mais novo e reconecte o controle. Ainda ruim? Ligue **Jogo > Controle > Compatibilidade de controle (ler via SDL)**, ele lê o controle só pelo SDL. Vale a partir da próxima abertura.

### 34. Uso um DualSense mas vejo botões de Xbox (Y A X)

Escolha PlayStation em **Jogo > Controle > Ícones dos botões**. Vale com o jogo fechado.

### 35. Coreano / japonês / chinês sai quebrado no chat

Deixe **Jogo > Entrada > Corrigir a digitação de texto no jogo (coreano, japonês, chinês)** ligado. Se a última letra coreana só aparece depois do Espaço, aperte Espaço uma vez antes do Enter.

### 36. Quero que o Command funcione como Ctrl

Ligue **Jogo > Entrada > Usar a tecla Command esquerda como Ctrl**.

### 37. Os cantos ativos disparam em tela cheia / o som estala ou engasga

Os dois foram corrigidos no Silver Wine sp14 (launcher 0.4.2): os cantos ativos não disparam mais em tela cheia ([#14](https://github.com/SELCORE/silver-palace-launcher/issues/14)) e os estalos quando o jogo abre o ajudante web sumiram. Atualize, o Wine novo entra sozinho.

## Desempenho, Wine e coisas avançadas

### 38. Menos de 16 GB de memória, e o jogo engasga ou fecha

O jogo pede 16 GB ou mais. Feche outros apps e tente **Avançado** > Wine > **Tipo** > **Máquinas modestas**, deixe **Avançado > Gráficos > Reduzir a memória gráfica em Macs de 16 GB** ligado, ou simplesmente ligue **Avançado > Solução de problemas > Modo para Macs mais fracos**.

### 39. As ventoinhas ficam barulhentas

Escolha **Gráficos > Gráficos do jogo > Silencioso** (60 FPS, qualidade menor) e ligue **Usar “Silencioso” na bateria**. Deixe também **Avançado > Início do jogo e launcher oficial > Fechar o launcher oficial quando a janela do jogo abrir** ligado, senão o launcher oficial fica ocupando um núcleo da CPU.

### 40. O que é o Wine arm64?

**Experimental > Wine > Wine arm64 (sem Rosetta)** roda o Wine e os gráficos sem Rosetta. Precisa do macOS 27 ou mais novo. É experimental: só foi testado até a janela do jogo, desenha com outro tradutor no lugar do D3DMetal (MetalFX só se você escolher o DirectX 11), e ninguém sabe ainda como o antitrapaça vê isso. Desligar volta para o Wine normal.

### 41. Variáveis de ambiente próprias

**Avançado > Variáveis de ambiente**: digite `NOME=valor` separados por espaço e aperte Return. Wine, o launcher oficial e o jogo recebem todas, a partir da próxima abertura. **Adicionar valor sugerido** tem valores prontos (Metal HUD, limite DX11 60/30 fps). Nomes que o Wine precisa para abrir (DYLD_*, WINEPREFIX, PATH, …) são bloqueados. Se o jogo parar de abrir, esvazie o campo.

### 42. Reinstalar ou desligar o Wine

**Avançado** > Wine > **Reinstalar o Silver Wine** baixa de novo. **Ferramentas** > **Fechar todo o Wine** fecha todos os processos do Wine deste launcher, **Pasta de registros** abre os logs.

### 43. O Wine deixa processos depois de sair

Aperte **Forçar encerramento** (ou **Fechar todo o Wine**). Se acontecer muito, mande um relatório.

## Sobre este launcher

### 44. Não entendo nada disso, só conserta pra mim

Sinceramente, então joga num PC com Windows. Este é um launcher de Mac não oficial, sem suporte oficial, rodando um jogo de Windows pelo Wine, então às vezes alguma coisa vai quebrar. Pra consertar qualquer coisa, a gente precisa que você conte o que aconteceu e envie **Avançado > Solução de problemas > Relatar um problema…**. Se isso for trabalho demais, o Windows é bem mais fácil e é a escolha certa.

## Ainda não resolveu?

- Ligue **Avançado > Solução de problemas > Registro de diagnóstico (deixa o jogo mais lento)**, faça o problema acontecer uma vez, mande **Avançado > Solução de problemas > Relatar um problema…** (qualquer idioma serve) e depois desligue o registro.
- Pergunte na [comunidade do Discord](https://discord.gg/y9mxJv2ctT).
- Problemas conhecidos e outros relatórios: [GitHub Issues](https://github.com/SELCORE/silver-palace-launcher/issues).
