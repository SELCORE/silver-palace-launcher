# Launcher de Silver Palace para Mac: perguntas frequentes

[English](FAQ.en.md) · [한국어](FAQ.ko.md) · [日本語](FAQ.ja.md) · [简体中文](FAQ.zh-Hans.md) · [繁體中文](FAQ.zh-Hant.md) · [ไทย](FAQ.th.md) · [Français](FAQ.fr.md) · [Deutsch](FAQ.de.md) · [Español](FAQ.es.md) · [Русский](FAQ.ru.md) · **Português (Brasil)** · [Bahasa Indonesia](FAQ.id.md)

Procure o seu problema. Cada resposta traz a causa, a solução e o ajuste certo (launcher 0.5.0). Abra os ajustes com o botão **Ajustes** na tela principal ou com ⌘,. São sete abas: **Geral**, **Gráficos**, **Jogo** e **Espaço** para o dia a dia, e **Solução de problemas**, **Avançado** e **Experimental** para resolver problemas. Os ajustes pouco usados ficam recolhidos em uma linha, clique para abrir. Não sabe por onde começar? Aperte **Solução de problemas > Corrigir automaticamente** e depois **Só verificar**. Se não resolver, relate o problema ou pergunte no [Discord](https://discord.gg/y9mxJv2ctT).

- [Antes de começar](#antes-de-começar) (9)
- [Instalação e download](#instalação-e-download) (18)
- [Atualizações](#atualizações) (8)
- [Abrir e fechar](#abrir-e-fechar) (14)
- [Login e conta](#login-e-conta) (7)
- [Tela e gráficos](#tela-e-gráficos) (21)
- [Controle, comandos e som](#controle-comandos-e-som) (13)
- [Idioma](#idioma) (4)
- [Desempenho, calor e memória](#desempenho-calor-e-memória) (8)
- [Wine e ajustes avançados](#wine-e-ajustes-avançados) (8)
- [Usando o launcher](#usando-o-launcher) (4)
- [Relatos e ajuda](#relatos-e-ajuda) (7)

## Antes de começar

### 1. O que é este launcher? É oficial?

Não é oficial. É um launcher gratuito que roda a versão de Windows do Silver Palace em Macs com Apple Silicon, usando o Wine (software que roda programas de Windows no Mac) e o D3DMetal da Apple. Não tem ligação com Elementa Games, Apple ou CodeWeavers.

O download, a instalação e os patches do jogo continuam sendo feitos pelo launcher oficial da empresa. Este launcher roda ele escondido em segundo plano e ajusta tudo para o seu Mac. O suporte do jogo não atende Mac, então relate os problemas do launcher aqui.

### 2. Posso ser banido por usar isso?

Ninguém pode prometer que é seguro. A empresa não dá suporte oficial a Mac nem a Wine, e de fora não dá para saber como o anti-cheat (ACE) decide. O que acontecer com a sua conta é por sua conta e risco.

Para diminuir o risco, não mexa na aba **Experimental**. Ray tracing, MetalFX para a geração de quadros FSR, o tratamento do tpshell, o Wine arm64 e a troca de contas têm cada um o seu aviso de banimento. Se você não pode perder a conta de jeito nenhum, o mais seguro é jogar no Windows.

### 3. Roda no meu Mac?

- **Chip**: só Apple Silicon (M1 ou mais novo). Macs com Intel não funcionam.
- **macOS**: o 27 é o recomendado. Também está confirmado que o jogo abre do 26.6 em diante. No 26.2 e no 15.5 a janela do jogo nunca apareceu. Do 26.3 ao 26.5 ainda não há relatos. O launcher em si abre a partir do macOS 14.
- **Memória**: o mínimo é 16 GB. Com 8 GB é muito difícil jogar: em um M2 com 8 GB, uma pessoa teve só cerca de 1 a 10 FPS, mesmo com **Máquinas modestas** ligado e os gráficos no mínimo.
- **Espaço livre**: cerca de 124 GB para o primeiro download, mais alguns GB para o Wine e o ambiente Windows.
- **Rosetta 2**: obrigatório.

Os Macs que já foram testados estão na [tabela de compatibilidade](README.pt-BR.md#compatibilidade-com-mac-relatos-recebidos-até-agora).

### 4. Quantos FPS eu vou ter?

Depende muito do Mac, da resolução e da cena. Alguns relatos até agora:

- **M1 Pro 16 GB** (Equilibrado, upscaling, 1728x1117, limite de 60): uns 30 nas primeiras áreas, com média de 41 a 51 FPS registrada pelo launcher
- **M5 Pro 24 GB** (limite de 60): média de 50 a 58 FPS em sessões longas, caindo para 10 a 36 nos momentos pesados

As primeiras vezes são mais lentas porque os shaders ainda estão sendo criados. Para compartilhar o seu resultado, abra **Relatar um problema…** e escolha **Funciona: compartilhar os resultados do meu Mac**.

### 5. O jogo tem 42 GB. Por que preciso de 124 GB?

O download tem cerca de 42 GB, mas as partes compactadas e os arquivos extraídos ficam juntos no disco por um tempo. Os requisitos oficiais de PC também pedem 115 GB (na conta do Windows), o que dá uns 124 GB no Mac.

O launcher confere o espaço livre antes do primeiro download. Se faltar, ele avisa e você pode escolher **Baixar mesmo assim**, mas se o disco encher no meio, a instalação falha. Se não couber, mude para um SSD externo antes de baixar.

### 6. Como instalo o Rosetta 2?

Abra o Terminal, cole esta linha e aperte Return.

`softwareupdate --install-rosetta --agree-to-license`

Depois volte ao launcher e aperte o botão grande de novo. Só precisa uma vez. Em **Solução de problemas > Só verificar** dá para ver se já está instalado.

### 7. Posso trazer o jogo do meu PC com Windows?

Sim. Copie a pasta do jogo para o Mac, com um disco externo por exemplo, e escolha ela com **Jogo > Importar pasta do jogo…**. Ela é copiada para `C:\Games\SilverPalace`, dentro do ambiente Windows do launcher.

- Antes, termine de preparar o Wine com **Preparar**.
- Se já houver um jogo nesse lugar, ele é substituído.
- Vindo de outro disco, você precisa de espaço livre para o jogo inteiro.
- Se o launcher oficial não reconhecer a pasta, ele pode pedir para baixar de novo mesmo assim.
- Para jogar também precisa do launcher oficial. Se não tiver, instale com **Baixar** ou **Jogo > Instalar pelo instalador…**.

### 8. Já tenho CrossOver ou Whisky. Tem problema?

Não. Este launcher usa o próprio Wine e o próprio ambiente Windows, e o **Forçar encerramento** só fecha os processos dele. Se você já baixou o jogo lá, **Jogo > Procurar jogo já baixado…** encontra e traz. Discos externos também entram na busca.

### 9. Onde ficam os arquivos?

Wine, ambiente Windows, jogo, ajustes e registros ficam todos em uma pasta só.

`~/Library/Application Support/Silver Palace Launcher`

Em **Espaço > Pasta de dados** você vê o tamanho e com **Mostrar no Finder** abre a pasta. Não apague nem mova nada lá dentro na mão. Para mudar de lugar use **Mover para um SSD externo…**, e para liberar espaço use **Limpeza**.

## Instalação e download

### 10. Como instalo tudo, do começo ao fim?

- Baixe o `SilverPalaceLauncher.dmg` na [página de versões](https://github.com/SELCORE/silver-palace-launcher/releases/latest), abra e arraste o app para a pasta **Aplicativos**.
- Abra pelo Aplicativos. Se o macOS bloquear, veja a próxima pergunta.
- Aperte **Instalar** uma vez. Ele usa os ajustes recomendados para o seu Mac e baixa tudo, inclusive o jogo. Ao apertar, você também aceita a licença do D3DMetal da Apple, que dá para ler logo abaixo do botão.
- Aceite os termos da empresa do jogo e faça login você mesmo quando a janela aparecer. Quando o botão mostrar **Jogar**, é só jogar.

Tem um guia com imagens em [Comece aqui](START.pt-BR.md).

### 11. O macOS não me deixa abrir o app na primeira vez

O app não é notarizado, então o macOS bloqueia uma vez. É normal.

- Abra o launcher pelo Aplicativos e aperte **OK** quando o aviso aparecer. Não aperte **Mover para o Lixo**.
- Abra **Ajustes do Sistema > Privacidade e Segurança**, role até o fim e aperte **Abrir Mesmo Assim**.
- Aperte **Abrir Mesmo Assim** de novo e digite a senha do Mac ou use o Touch ID, se pedir.

Se disser que o app está danificado, apague e baixe o dmg de novo na página de versões.

### 12. Preciso da configuração personalizada?

Não. **Instalar** já usa os ajustes recomendados para o seu Mac. **Configuração personalizada**, logo abaixo, é para quem quer escolher logo de cara o motor gráfico, o DirectX, o comportamento ao jogar e os controles. Nos dois casos, dá para mudar tudo depois nos ajustes.

### 13. A preparação (ambiente Windows) trava ou mostra um erro de kernel32.dll

Acontece quando o disco enche ou a preparação é interrompida no meio. Nos nossos testes, os dois casos mostravam exatamente o mesmo `could not load kernel32.dll (c0000135)`. ([#17](https://github.com/SELCORE/silver-palace-launcher/issues/17))

- Atualize o launcher para a 0.4.6 ou mais nova. Ele percebe um ambiente pela metade e cria de novo.
- Libere pelo menos 2,5 GB.
- Aperte o botão grande de novo, ou **Solução de problemas > Corrigir automaticamente**.
- Criar leva de 1 a 2 minutos. Não feche nada enquanto isso.

Depois disso talvez você precise entrar na conta de novo.

### 14. O download fica em "Verificando o instalador oficial"

Em algumas redes, o servidor do instalador da empresa não responde. O launcher espera no máximo 45 segundos por tentativa e depois baixa direto do CDN oficial.

- Atualize o launcher e espere um ou dois minutos.
- Tente outra rede, como a internet do celular.
- Ainda parado? Baixe você mesmo o instalador de PC no [site oficial](https://silverpalace.elementagames.com) e escolha ele com **Jogo > Instalar pelo instalador…**.

### 15. Abriu uma janela de instalação. O que eu aperto?

É o instalador oficial da empresa. Leia e aceite os termos e aperte Instalar. Quem precisa aceitar é você, por isso o launcher não aperta no seu lugar.

Deixe o local no padrão, `C:\Program Files\SilverPalaceLauncherGlobal`. Essa unidade C: é um disco virtual dentro da pasta de dados do launcher. Se você moveu essa pasta para um disco externo, o jogo também fica lá.

### 16. Na primeira instalação, o que acontece depois que o launcher oficial abre?

O launcher aperta o botão de download do launcher oficial por você. Se aparecer antes uma janelinha e ele não conseguir, o launcher oficial fica aberto: confira o local e continue você mesmo. Nos dois casos, o progresso aparece na tela principal deste launcher.

### 17. O download falha com "Failed to fetch settings (- 4 )"

O launcher oficial mandou os dados do seu aparelho para o servidor da empresa, e o servidor recusou. Ele chegou ao servidor, então não é falta de internet. Ainda não sabemos por que recusa. O que dá para tentar (nada disso é solução confirmada):

- Veja em **Ajustes do Sistema > Geral > Data e Hora** se a hora é ajustada automaticamente
- Desligue a VPN, se usar uma. Se não usar, tente outra rede
- Tente de novo mais tarde

Se continuar, relate o problema com o seu país e se você usa VPN.

### 18. O launcher oficial diz que meu PC é fraco demais

Ele compara as peças do seu Mac com as de um PC com Windows, por isso esse aviso pode aparecer. Aperte Confirmar e siga. Não bloqueia nem o download nem o jogo. Para saber se dá mesmo para jogar, olhe a [tabela de compatibilidade](README.pt-BR.md#compatibilidade-com-mac-relatos-recebidos-até-agora).

### 19. O download está muito lento

Quem baixa é o launcher oficial, então a velocidade depende do servidor da empresa e da sua conexão.

- Use cabo ou chegue mais perto do roteador. Se usa VPN, compare com e sem.
- Quando o Mac dorme, o download também para. Ligue na tomada e desative o repouso automático.
- Se o número não muda há muito tempo, veja "Download parado" mais abaixo.

### 20. Posso fechar o launcher ou desligar o Mac durante o download?

Pode. O que já baixou fica salvo e continua na próxima vez. Se você só fechar a janela, o launcher fica na barra de menus e segue baixando. Depois de desligar ou de o Mac dormir, abra o launcher e aperte **Retomar**.

Não feche nada enquanto os arquivos são extraídos ou a pasta de dados é movida.

### 21. Diz que o download está parado

Aperte **Retomar** e o launcher oficial continua baixando. Se não der, abra a janela dele com **Mostrar launcher** e aperte Continuar lá. Se houver um erro nessa janela, essa é a causa. Não dá para continuar com o jogo aberto.

### 22. O launcher oficial diz "Installing", mas aqui diz que parou (por exemplo, em 44,1 GB)

O download acabou e o launcher oficial está extraindo os arquivos. A pasta não cresce nesse tempo, então versões antigas achavam que tinha parado. Agora aparece que os arquivos do jogo estão sendo extraídos. Não aperte **Retomar**, só espere. Dependendo do Mac e do disco pode demorar bastante, e ainda precisa de espaço livre.

### 23. Dá para instalar em um SSD externo?

Dá. O mais rápido é usar **Espaço > Mover para um SSD externo…** antes de baixar o jogo.

- O disco precisa ser **APFS** ou **Mac OS Expandido**. exFAT e NTFS não servem. Formatar no Utilitário de Disco apaga tudo, então faça backup antes.
- Deixe conectado para jogar. Se faltar, o launcher diz qual disco precisa.
- HDs e pendrives lentos demoram para carregar e engasgam, não recomendamos.

### 24. Quero mover o jogo instalado para outro disco

Aperte **Espaço > Mover para um SSD externo…** e escolha um lugar. Wine, ambiente Windows e jogo vão juntos, e no lugar antigo fica só um link. Ele confere o espaço, copia, compara com o original e só então esvazia o lugar antigo. Se a cópia falhar, seus dados continuam como estavam.

Antes, feche o jogo e o launcher oficial. Não feche o launcher nem desconecte o disco até terminar. Para voltar, aperte **Trazer de volta para este Mac** no mesmo lugar.

### 25. O instalador mostra `Storage available: -1B`

O espaço livre era lido errado em caminhos de discos externos. Foi corrigido no Silver Wine sp12. Veja em **Avançado** > Wine se você tem o sp12 ou mais novo e deixe a pasta de instalação no padrão.

### 26. O jogo está instalado, mas o launcher quer baixar de novo

O launcher perdeu o lugar onde o jogo está. Antes de baixar de novo, tente nesta ordem. ([#11](https://github.com/SELCORE/silver-palace-launcher/issues/11))

- Se usa disco externo, confira se está conectado
- Aperte **Jogo > Encontrar o jogo > Procurar novamente** (com o launcher aberto ele também procura sozinho a cada 30 segundos)
- No mesmo lugar, escolha o programa do jogo com **Escolher executáveis manualmente**
- Se a pasta do jogo está em outro lugar, use **Jogo > Importar pasta do jogo…**

### 27. Como verifico ou reparo os arquivos do jogo?

Quem cuida dos arquivos do jogo é o launcher oficial. Abra a janela dele com **Mostrar launcher** na tela principal e faça por lá. **Corrigir automaticamente** e **Só verificar** deste launcher só olham o Wine e o ambiente, não se os arquivos do jogo estão corrompidos por dentro.

## Atualizações

### 28. Como o launcher se atualiza?

Sozinho, enquanto **Geral > Atualizar o launcher automaticamente** estiver ligado (padrão). Ele verifica ao abrir e a cada 30 minutos, baixa em segundo plano e se troca quando você fecha a janela ou sai do launcher. Enquanto você joga, ele espera. Atualizações pequenas chegam sem aviso.

Para fazer na hora, aperte **Geral > Verificar agora**. As novidades estão na [página de versões](https://github.com/SELCORE/silver-palace-launcher/releases).

### 29. O launcher não atualiza

- Ele precisa estar na pasta **Aplicativos**. Se você abriu pelo Downloads ou pelo dmg, mova e abra de novo.
- Ele não se troca com o jogo ou o launcher oficial abertos. Feche e tente de novo.
- Em redes que bloqueiam o GitHub, ele não acha versões novas.

Se nada disso ajudar, baixe o dmg e substitua o app no Aplicativos. O jogo e os ajustes ficam em outra pasta e não mudam.

### 30. A versão nova está com problema. Posso voltar?

Pode, a versão de antes da atualização fica guardada. Aperte o botão com a versão em **Solução de problemas > Voltar para uma versão anterior**. Se você nunca atualizou pelo app, o botão não aparece. Depois conte o que estava errado para a gente corrigir.

### 31. Como os patches do jogo são instalados?

Aperte **Jogar**. O launcher oficial procura um patch e baixa. Quando terminar, aperte **Jogar** de novo. Para olhar antes, aperte **Verificar atualizações do jogo** na tela principal.

Com **Avançado > Início do jogo e launcher oficial > Procurar patches do jogo automaticamente** ligado (padrão), ele também verifica e baixa a cada 6 horas enquanto a janela está fechada, o launcher está na barra de menus e o Mac está na tomada.

### 32. A atualização começa do zero toda vez que aperto Jogar

Versões antigas podiam pausar ou fechar o launcher oficial enquanto ele ainda aplicava um patch. Desde a 0.4.6, o launcher espera os arquivos do jogo pararem de mudar. Atualize e deixe o patch terminar uma vez.

Se ainda acontecer, deixe o launcher oficial aberto com **Mostrar launcher** até a atualização acabar e relate o problema.

### 33. O jogo baixou uma atualização pequena, fechou e não voltou

O jogo baixa as correções sozinho, fecha e espera que o launcher oficial abra ele de novo. Versões antigas às vezes fechavam o launcher oficial antes. Desde a 0.4.7 ele fica aberto até a verificação acabar, e se o jogo mesmo assim não voltar, o launcher abre ele mais uma vez. Se ainda acontecer depois de atualizar, é só apertar **Jogar** de novo.

### 34. Posso fazer o pré-download da próxima versão?

Ainda não. Até agora não vimos o launcher oficial do Silver Palace oferecer pré-download. Quando tiver, colocamos aqui também.

### 35. Preciso atualizar o Wine também?

Não, o launcher faz isso. Quando sai um Silver Wine novo, ele troca com o jogo e o launcher oficial fechados. Para trocar na hora, aperte **Substituir agora** em **Avançado** > Wine. O jogo e o login continuam. Um Wine que você mesmo instalou não é mexido.

## Abrir e fechar

### 36. O jogo não abre. O que faço primeiro?

- Leia a mensagem perto do botão grande, ela quase sempre diz o motivo.
- Aperte **Solução de problemas > Corrigir automaticamente**. Os arquivos do jogo não mudam.
- Aperte **Solução de problemas > Só verificar**. Se aparecer um botão ao lado de uma linha, aperte ele
- Se o macOS é 26.2 ou mais antigo, atualize
- Abra o launcher oficial com **Mostrar launcher** e veja se há outra janela ou erro
- Reinicie o Mac e tente de novo
- Ainda não foi? Use **Solução de problemas > Relatar um problema…**

### 37. Quanto tempo leva para a janela do jogo aparecer?

No Mac do desenvolvedor, uns 16 a 26 segundos do zero, e de 9 a 13 segundos quando o launcher oficial já espera em segundo plano. Pode levar mais dependendo do Mac, do disco e de patches. A primeira vez de todas pode levar alguns minutos por causa dos shaders. Se a memória ou a CPU estiverem se mexendo no registro ao vivo, espere mais um pouco.

### 38. Às vezes não abre

Com **Avançado > Início do jogo e launcher oficial > Tentar de novo se Jogar falhar** ligado (padrão), ele tenta até três vezes, depois de 5, 10 e 20 segundos. Se as três falharem, veja o launcher oficial com **Mostrar launcher**. Muitas vezes tem uma atualização ou um aviso esperando lá.

### 39. Aparece "no Qt platform plugin could be initialized"

Depois de trocar o motor gráfico, falta um arquivo que o launcher oficial precisa (d3d9.dll). As versões atuais colocam de volta quando você aperta **Jogar**. Se continuar, aperte **Solução de problemas > Corrigir automaticamente**.

### 40. A janela do jogo nunca aparece, mas a memória não para de subir

É um problema relatado no macOS 26.2 e no 15.5. Trocar o motor não ajudou, mas o mesmo Mac abriu o jogo depois de atualizar para o macOS 27. Atualize em **Ajustes do Sistema > Geral > Atualização de Software**. ([#6](https://github.com/SELCORE/silver-palace-launcher/issues/6)) ([#9](https://github.com/SELCORE/silver-palace-launcher/issues/9))

Para o Mac não travar, o launcher fecha o jogo se ele passar de 70% da memória antes de a janela aparecer (40% se a pressão de memória for crítica). Depois que a janela apareceu, ele nunca fecha o jogo por causa da memória.

### 41. O jogo está aberto, mas não acho a janela

Ela pode estar em outra mesa, em tela cheia ou guardada no Dock. Procure com o Mission Control (F3 ou ⌃↑) ou pelo ícone do jogo no Dock, e olhe o monitor externo também. O registro ao vivo na tela principal mostra onde ela está.

### 42. A janela do jogo está toda preta ou parece congelada

Clique nela para trazer para a frente. Quando outras janelas cobrem tudo, o jogo para de desenhar. Se o clique não muda nada e só se ouve o som, veja a próxima pergunta.

### 43. Fica preso no aviso de epilepsia (com som)

O macOS parou de aceitar os comandos gráficos do jogo, então esperar não resolve. ([#18](https://github.com/SELCORE/silver-palace-launcher/issues/18))

- Desde a 0.4.6, o launcher avisa em 10 a 40 segundos e reinicia o jogo uma vez se acontecer nos primeiros 5 minutos.
- Para fazer você mesmo, aperte **Forçar encerramento** e abra de novo. Para algumas pessoas funcionou ao abrir outra vez.
- Se acontece muito, desligue **Gráficos > Motor gráfico > Upscaler MetalFX (DLSS)**, e também **Renderizar com Metal 4** e **Geração de quadros FSR via MetalFX (experimental)** em **Experimental > Gráficos** se você tiver ligado.

Ainda estamos procurando a causa exata.

### 44. O jogo fecha logo depois de abrir

- Atualize o launcher para a 0.4.6 ou mais nova. Antes, o ray tracing podia continuar ligado nos ajustes do jogo mesmo desligado no launcher, e o jogo caía em menos de um minuto. Já foi corrigido.
- Escolha **Máquinas modestas** em **Gráficos > Modo de desempenho** e tente de novo. Se funcionar, a causa é um ajuste gráfico.
- Se você escreveu algo em **Avançado > Variáveis de ambiente**, apague.
- Se continuar fechando, relate o problema logo em seguida. Assim vão junto os dados da sua última sessão.

### 45. O jogo travou. Como fecho?

Aperte o **Forçar encerramento** vermelho na tela principal ou ⌃⌥⌘G. Isso fecha o jogo, o launcher oficial escondido e todos os processos do Wine que sobraram deste launcher, mesmo que o próprio Wine esteja travado. Outros apps não são afetados. O que não foi salvo pode se perder.

Para ser automático, ligue **Solução de problemas > Fechar automaticamente o jogo travado**. Se o jogo ficar mais de 30 segundos sem responder na frente, ele espera mais 1 minuto e fecha.

### 46. Sobraram processos do Wine depois de fechar o jogo

Pode ser só o launcher oficial descansando em segundo plano para a próxima vez. Nesse caso ele quase não usa CPU. Para fechar tudo, aperte **Forçar encerramento**, ou **Avançado** > Wine > **Ferramentas** > **Fechar todo o Wine**. Fechar processos um a um no Monitor de Atividade, ou forçar o launcher a fechar, costuma deixar mais restos.

### 47. Dá para pular o launcher oficial?

Não. O jogo só roda quando o launcher oficial abre ele, então este launcher inicia o oficial escondido e aperta os botões por você. Com **Avançado > Início do jogo e launcher oficial > Abrir o launcher oficial antes, ao abrir este launcher**, ele verifica atualizações antes e fica esperando, e o jogo abre mais rápido.

### 48. Dá para começar o jogo assim que abro o launcher?

Ligue **Geral > Iniciar o jogo ao abrir o launcher**. Logo acima, **Quando o jogo fechar** define se o launcher volta a aparecer, fecha ou fica como está depois que você joga.

### 49. Abrir a central do usuário fecha o jogo com "fatal error"

As páginas web dentro do jogo não conseguiam usar a GPU no Wine. As versões atuais desligam a GPU para essas páginas a cada abertura, no arquivo de ajustes do jogo (Engine.ini). Atualize o launcher e sempre abra o jogo por ele. ([#12](https://github.com/SELCORE/silver-palace-launcher/issues/12))

## Login e conta

### 50. O login mostra "Authentication failed"

O login abre no seu navegador padrão. Uma pessoa não conseguia com o Safari como padrão e conseguiu depois de mudar para o Chrome. Ainda não sabemos o que atrapalha no Safari. ([#7](https://github.com/SELCORE/silver-palace-launcher/issues/7))

- Coloque o Chrome ou outro navegador em **Ajustes do Sistema > Mesa e Dock > Navegador padrão**
- Recomece o login pelo jogo

### 51. A janela de login está preta

Acontece com o DX11. Feche o jogo, coloque o DirectX em **Automático** ou DX12 em **Gráficos > Motor gráfico** e abra de novo. O motor DXMT só aceita DX11, então mude também o motor para D3DMetal.

### 52. O login falha com -21001 ou fica carregando para sempre

O jogo não consegue chegar ao servidor de configuração ou de login. Também acontece no Windows e é um problema de rede.

- Veja se `login.elementagames.com` abre no navegador
- Tente outra rede. Para alguém funcionou com a internet do celular
- Tente uma VPN em Singapura ou no Japão
- Se já usa VPN, desligue

### 53. Quero usar um proxy

Coloque `host:port` ou `socks5://host:port` em **Avançado > Variáveis de ambiente > Proxy** e aperte Return (exemplo: `127.0.0.1:7890`). Ele é passado para o launcher oficial, o jogo e as páginas de login, mas ainda não confirmamos quais usam de verdade. Se não funcionar, uma VPN para o Mac inteiro é mais confiável. Deixe vazio para desligar.

### 54. Preciso entrar na conta toda vez

Uma vez depois de uma atualização ou de recriar o ambiente Windows é normal. Também pode acontecer ao ligar ou desligar o Wine arm64. Se for sempre, saia pelo menu do jogo em vez de **Forçar encerramento**, e se continuar, relate o problema.

### 55. Dá para trocar rápido entre várias contas?

Existe um recurso experimental. Ligue **Experimental > Contas > Troca de conta** e depois:

- Entre na conta dentro do jogo, feche o jogo e aperte **Salvar login atual**.
- Mais tarde, escolha uma conta e aperte **Usar esta**. O estado de antes da troca fica guardado como **Antes da última troca**.

**Leia isto antes de ligar.** Ele copia os arquivos de login e valores do registro do jogo. Se a empresa não gostar, sua conta pode ser banida. As contas salvas nunca saem deste Mac nem vão nos relatórios. Só dá para trocar entre contas salvas com o mesmo tipo de Wine.

### 56. Posso usar minha conta do Windows ou do celular?

Você entra com a sua conta da empresa. Este launcher roda a versão normal de Windows, então use a mesma conta e o mesmo servidor do Windows. Como o progresso é compartilhado entre aparelhos quem decide é a empresa, veja os avisos do jogo. O launcher nunca pede nem envia sua senha. Se algum launcher pedir, é falso.

## Tela e gráficos

### 57. D3DMetal ou DXMT?

Escolha em **Gráficos > Motor gráfico > Motor**.

- **D3DMetal (padrão, recomendado)**: feito pela Apple, aceita DX11 e DX12 e pode usar MetalFX.
- **DXMT**: só DX11. Bom para comparar se o D3DMetal der problema. Tem falhas de pontos pretos e de janela de login preta.

O novo motor vale a partir da próxima vez que abrir.

### 58. Como instalo o D3DMetal?

Aperte **Gráficos > Obter D3DMetal…**, leia e aceite a licença da Apple, e o launcher baixa e instala: 4.0 beta no macOS 27 e 3.0 nos mais antigos. Ele também confere a soma de verificação e a assinatura da Apple.

Você também pode baixar o "Evaluation environment for Windows games" da Apple e adicionar a imagem de disco com **Importar…**. Sem o D3DMetal, o jogo abre com o DXMT.

### 59. D3DMetal 4.0 beta ou 3.0?

No macOS 27 o padrão é a 4.0 beta. Se a imagem congelar ou o jogo não abrir, mude para a 3.0 em **Gráficos > Versão do D3DMetal**. Ela é baixada e trocada. Depois da troca os shaders são refeitos, então pode engasgar nas primeiras vezes. **Renderizar com Metal 4** e os recursos experimentais de geração de quadros só funcionam na 4.0. Se linhas azuis piscarem, atualize o macOS primeiro e tente a 3.0 se elas continuarem.

### 60. DirectX: Automático, DX11 ou DX12?

Deixe em **Automático**. O DX11 pode deixar a janela de login do jogo preta, então só escolha se tiver um motivo. Com o motor DXMT precisa ser DX11.

### 61. O que é MetalFX (DLSS) e como ligo?

O jogo desenha em resolução menor e a tecnologia da Apple aumenta a imagem, o que sobe os FPS.

- Ligue **Gráficos > Motor gráfico > Upscaler MetalFX (DLSS)** e reinicie o jogo. Em instalações novas vem desligado.
- Nos gráficos do jogo, escolha DLSS no anti-aliasing.

Uma pessoa relatou travamento depois de uns 15 minutos com ajustes muito pesados (4K Ultra). Se acontecer, desligue o MetalFX e escolha TSR ou FSR no jogo.

### 62. Os FPS estão baixos. Como aumento?

Tente um de cada vez, começando pelo que mais ajuda.

- Jogue mais algumas vezes. No começo fica lento por causa da criação dos shaders.
- Desligue **Gráficos > Tela > Resolução Retina (mais nítida, porém mais pesada)**
- Use um upscaler no jogo (DLSS, TSR, FSR) com qualidade Equilibrado ou Desempenho
- Aperte **Equilibrado** ou **Silencioso** em **Gráficos > Modo de desempenho**
- No jogo, baixe a névoa volumétrica, a iluminação e as sombras
- Ligue na tomada, tire do modo de pouca energia e feche apps pesados como o navegador

### 63. O que os botões Silencioso, Equilibrado e Desempenho mudam?

Os três primeiros mudam só o limite de FPS e o nível de qualidade no arquivo de ajustes do jogo. Resolução, anti-aliasing e geração de quadros não mudam. **Máquinas modestas** também desliga recursos pesados como MetalFX e ray tracing.

- **Silencioso**: 60 FPS, qualidade baixa. Bom para as ventoinhas e a bateria.
- **Equilibrado**: 60 FPS, qualidade média. Muda para “Silencioso” ao iniciar na bateria.
- **Desempenho**: 120 FPS, qualidade alta. Muda para “Silencioso” ao iniciar na bateria.
- **Máquinas modestas**: 60 FPS, qualidade baixa. Recursos pesados desligados, com o Wine leve.

Se os botões estão cinza, o jogo está aberto. Feche e aperte de novo. Se o jogo nunca foi aberto, os gráficos entram na segunda vez. Os ajustes antigos do jogo ficam salvos, e **Voltar** logo abaixo traz de volta. Se você mudou coisas em separado e não é nenhum dos quatro, nenhum botão fica aceso e a linha abaixo diz o que está diferente.

### 64. Como vejo os FPS?

Ligue **Gráficos > Tela > Metal HUD (mostra FPS e tempo de GPU)** e reinicie o jogo. Os FPS e o tempo de GPU aparecem no canto da tela. Mesmo desligado, a tela principal do launcher mostra a média de FPS da sua última sessão.

### 65. Os FPS travam em 48 ou 60

- Veja o limite de FPS e o V-Sync no jogo. **Silencioso** e **Equilibrado** limitam em 60.
- Em uma tela de 60 Hz, não passar de 60 é normal.
- Se o DXMT fica em 48 FPS num monitor de 144 Hz, escolha o valor real em **Gráficos > Tela > Taxa de atualização do monitor**.

### 66. Dá para limitar os FPS no DX11?

Escolha 30, 40, 60, 90, 120 ou **Conforme a tela** em **Gráficos > Tela > Limite de quadros DX11**. "Conforme a tela" divide a taxa de atualização por igual: 60 em 120 Hz e 72 em 144 Hz. Só aparece com o DXMT (e o Wine arm64). Com o D3DMetal, use o limite de FPS do jogo.

### 67. Engasga muito nas primeiras vezes

O motor gráfico está montando o cache de shaders. Engasga mais quando você vê uma área ou um inimigo pela primeira vez, e melhora depois de algumas sessões. O cache continua se você reinstalar o launcher ou o Wine, mas pode ser refeito quando o macOS ou o D3DMetal mudam.

### 68. Dá para salvar ou mover o cache de shaders?

Dá, em **Espaço > Cache de shaders**.

- **Fazer backup**: guarda as 2 últimas cópias dentro do launcher. Traga de volta com **Restaurar backup**.
- **Exportar…** / **Importar…**: leve para outro Mac. Só é usado se a geração da GPU e a versão do D3DMetal forem iguais.
- **Limpar…**: tente se a imagem estiver com defeito. Vai engasgar de novo nas próximas vezes.

Só funciona com o jogo fechado. Não importe arquivos de cache de desconhecidos.

### 69. A imagem está lavada (clara demais e acinzentada)

A saída HDR do jogo está ligada. O launcher desliga o HDR a cada abertura, então feche o jogo e abra pelo launcher. Não ligue o HDR no jogo. Se continuar assim, mude o motor para D3DMetal.

### 70. Pontos pretos ou buracos em árvores, cabelo ou pilares

É um problema conhecido do DXMT. Coloque **Gráficos > Motor gráfico > Motor** em D3DMetal e o DirectX em **Automático**. ([#10](https://github.com/SELCORE/silver-palace-launcher/issues/10))

### 71. O jogo congela de vez (travamento da GPU)

Todos os travamentos de GPU que pegamos no Mac do desenvolvedor aconteceram com o Metal 4 ligado. Agora ele vem desligado.

- Desligue **Experimental > Gráficos > Renderizar com Metal 4**
- Desligue **Upscaler MetalFX (DLSS)** e escolha TSR ou FSR no jogo
- Coloque a névoa volumétrica e a iluminação em médio
- Se usa o D3DMetal 4.0 beta, tente a 3.0

Depois de congelar, esperar não resolve. Use **Forçar encerramento**.

### 72. As cutscenes travam ou a imagem fica quebrada

Primeiro escolha **Máquinas modestas** em **Gráficos > Modo de desempenho**. Um toque desliga Metal 4, MetalFX, ray tracing e a geração de quadros FSR, diminui a memória gráfica, deixa os gráficos do jogo como em **Silencioso** e usa o Wine leve. **Voltar aos ajustes de antes de “Máquinas modestas”** traz seus ajustes de volta.

Se melhorar, ligue uma coisa de cada vez para achar a causa.

Linhas azuis brilhantes piscando na imagem? Atualize o macOS primeiro (**Ajustes do Sistema > Geral > Atualização de Software**). Se continuarem, mude para a 3.0 em **Gráficos > Versão do D3DMetal**. O relato veio de um Mac M6 com a 4.0 beta: com a 3.0 elas sumiram, e depois de atualizar o macOS sumiram também na 4.0.

### 73. O texto está minúsculo ou a imagem está borrada

Ligue **Gráficos > Tela > Resolução Retina (mais nítida, porém mais pesada)** e reinicie o jogo. São muito mais pixels e muito mais peso, então use também o upscaler do jogo. Qualidade de upscaler baixa demais também deixa borrado.

### 74. Em um monitor 4K o jogo é desenhado em 8K

Desligue **Resolução Retina (mais nítida, porém mais pesada)**. Quando a escala do macOS é 1x (4K usado direto em 3840x2160), ele se desliga sozinho. ([#8](https://github.com/SELCORE/silver-palace-launcher/issues/8))

### 75. O notch do MacBook cobre o topo do jogo

A tela cheia também usa a área ao lado do notch. Ligue **Gráficos > Tela > Mostrar o jogo abaixo do notch** nos ajustes e reinicie o jogo. As faixas ao lado do notch ficam pretas enquanto você joga, e a tela volta ao normal quando o jogo fecha. A opção só aparece em Macs com notch.

### 76. Dá para usar ray tracing?

Existe **Experimental > Gráficos > Ray tracing** como experimento, mas não recomendamos. O jogo só mostra a opção em placas NVIDIA fortes, então o launcher diz a ele que o seu Mac é uma RTX 5090. Os FPS caem muito e, se o anti-cheat não gostar, sua conta pode ser banida. Só funciona com o D3DMetal.

### 77. Dá para usar geração de quadros?

Existe **Experimental > Gráficos > Geração de quadros FSR via MetalFX (experimental)** como experimento. Precisa do D3DMetal 4 e do upscaler MetalFX ligado. No M5 Pro do desenvolvedor, em campo aberto, os quadros mostrados subiram de 79 para cerca de 97, mas os realmente desenhados caíram para cerca de 49. Parece mais fluido, mas não responde mais rápido.

No jogo é usado um arquivo do launcher no lugar do assinado pela AMD, então há risco de banimento. Enquanto está ligado, o limite de FPS do jogo fica bloqueado, então limite com **Limite de quadros da geração de quadros**.

## Controle, comandos e som

### 78. Quais controles funcionam?

O DualSense funciona no jogo, está confirmado. O jogo vê qualquer controle como um controle de Xbox. Conecte primeiro ao Mac por Bluetooth ou USB e depois abra o jogo. Outros controles podem funcionar, só não testamos todos. Conte quais funcionam e quais não.

### 79. O controle não é reconhecido ou os botões estão trocados

- Veja a conexão em **Ajustes do Sistema > Bluetooth**, desconecte e conecte de novo
- Feche o jogo e abra com o controle conectado
- Veja em **Avançado** > Wine se o Silver Wine é sp17 ou mais novo
- Ligue **Jogo > Controle > Compatibilidade de controle (ler via SDL)** e reinicie o jogo
- Feche programas de remapear botões e o Steam

### 80. Uso um DualSense, mas aparecem botões de Xbox (Y A X)

Escolha PlayStation em **Jogo > Controle > Ícones dos botões** e vai aparecer ✕ ○ □ △. Muda com o jogo fechado, e os botões continuam fazendo a mesma coisa.

### 81. As dicas ficam trocando entre teclado e controle

Em versões antigas do Silver Wine, movimentos mínimos do analógico causavam isso. Foi corrigido no sp11. Veja a sua versão em **Avançado** > Wine. Se acontecer na mais nova, confira se você não está encostando no mouse ou trackpad e se o analógico não tem drift.

### 82. Coreano, japonês ou chinês sai errado ou invisível no chat

Deixe **Jogo > Entrada > Corrigir a digitação de texto no jogo (coreano, japonês, chinês)** ligado. O texto que você está digitando pode ficar invisível até apertar a barra de espaço. É um problema conhecido. Para não perder a última letra, aperte espaço uma vez antes do Enter.

No Wine arm64, digitar coreano no chat ainda não funciona direito.

### 83. WASD não funciona se o teclado não está em inglês

O Silver Wine normal e o Wine arm64 (0.4.4 ou mais novo) foram feitos para mandar WASD com qualquer fonte de entrada. Se não funcionar, veja se o launcher e o Wine estão atualizados e, por enquanto, deixe o Mac em uma fonte de entrada em inglês. Se acontecer na versão mais nova, diga qual fonte de entrada você usa.

### 84. Quero usar o Command como Ctrl

**Jogo > Entrada > Usar a tecla Command esquerda como Ctrl** transforma o ⌘ esquerdo no Ctrl do Windows dentro do jogo. Vem ligado, desligue se não gostar.

### 85. O cursor do Mac fica na tela enquanto jogo

Às vezes o cursor que apareceu em um menu não some. Ainda estamos trabalhando nisso. Na maioria das vezes ele ficava depois de encostar no mouse ou trackpad jogando com controle, e sumia ao mexer o mouse mais um pouco. Ele também pode aparecer por causa do Dock quando encosta na borda de baixo.

### 86. Os cantos ativos disparam em tela cheia

Foi corrigido no Silver Wine sp14. Veja a sua versão em **Avançado** > Wine. Se ainda acontecer, desligue por enquanto em **Ajustes do Sistema > Mesa e Dock > Cantos de Acesso Rápido**. ([#14](https://github.com/SELCORE/silver-palace-launcher/issues/14))

### 87. O som estala ou corta

Os estalos na abertura e por volta dos 3 minutos foram corrigidos no Silver Wine sp14. Se ainda tiver:

- Veja se é só quando os FPS caem muito. Se for, baixe os gráficos
- Com fone Bluetooth, compare com o alto-falante do Mac ou um fone com fio
- Feche outros programas de áudio (dispositivos virtuais, gravadores)

### 88. Não sai som nenhum

- Veja o volume do Mac e o dispositivo em **Ajustes do Sistema > Som > Saída**
- Se conectou o fone depois de abrir o jogo, reinicie o jogo
- Veja no jogo o volume geral e o das vozes

Se os outros apps têm som e só o jogo não, relate o problema.

### 89. Como tiro uma captura de tela?

Aperte ⌘⇧9 com o jogo na frente. Só a janela do jogo é capturada e salva em **Imagens > Silver Palace** na sua pasta pessoal. Na primeira vez ele pede permissão para gravar a tela. Se você negou, ligue o launcher em **Ajustes do Sistema > Privacidade e Segurança > Gravação de Tela e Áudio do Sistema** e abra de novo. O ⌘⇧4 do macOS também funciona.

### 90. Quero desligar os atalhos

Desligar **Geral > Usar atalhos de teclado** tira os dois de uma vez: ⌘⇧9 (captura) e ⌃⌥⌘G (forçar encerramento). Bom quando eles brigam com outro app. Os dois continuam no ícone da barra de menus.

## Idioma

### 91. Como mudo o idioma do launcher?

Escolha entre 12 idiomas em **Geral > Idioma do launcher**. O launcher abre de novo para aplicar. Se alguma tradução estiver estranha, avise no Discord ou no GitHub.

### 92. Como mudo o idioma do texto do jogo?

Com **Geral > Mudar também o idioma do jogo** ligado, o texto do jogo segue o idioma do launcher. Para usar outro, desligue e mude nos ajustes do jogo. Se deixar ligado, a próxima abertura volta para o idioma do launcher. As vozes não mudam.

### 93. O jogo aparece no idioma errado

Russo, francês, alemão, tailandês, espanhol, português e indonésio se misturavam. Foi corrigido na 0.4.7, então atualize e aperte **Jogar** de novo. Se ainda estiver errado, diga qual idioma você escolheu e qual apareceu. Por enquanto, desligue **Mudar também o idioma do jogo** e escolha dentro do jogo.

### 94. Como mudo o idioma das vozes?

Nos ajustes do jogo. O launcher não mexe nas vozes. Ao escolher uma nova, o jogo pode baixar mais arquivos de voz.

## Desempenho, calor e memória

### 95. As ventoinhas fazem barulho e o Mac esquenta

É normal quando o jogo usa toda a GPU, mas dá para baixar bastante. No Mac do desenvolvedor, as ventoinhas ficaram quietas depois de limitar a 60 FPS, desligar a geração de quadros e deixar o modo de energia no Automático.

- Aperte **Silencioso** em **Gráficos > Modo de desempenho**, ou coloque o limite de FPS do jogo em 60
- Em **Ajustes do Sistema > Bateria**, mude o modo de energia de alta potência para Automático
- Deixe **Avançado > Início do jogo e launcher oficial > Fechar o launcher oficial quando a janela do jogo abrir** ligado. Senão o launcher oficial fica ocupando um núcleo da CPU

### 96. Quero jogar mais tempo na bateria

Ligue **Gráficos > Modo de desempenho > Usar “Silencioso” na bateria**. Abrindo na bateria, ele usa 60 FPS e qualidade baixa. Abrindo na tomada, seus ajustes voltam. Tirar da tomada no meio do jogo não muda na hora. Diminuir o brilho também ajuda.

### 97. 16 GB de memória ou menos, e engasga ou fecha

- Feche o navegador, o Discord e outros apps
- Ligue **Gráficos > Reduzir a memória gráfica em Macs de 16 GB**. Ele diz ao jogo que a memória gráfica é metade da memória do Mac. Só aparece em Macs de 16 GB ou menos e só vale com o D3DMetal
- Baixe a qualidade das texturas no jogo
- Desligue **Resolução Retina (mais nítida, porém mais pesada)**

Para fazer tudo de uma vez, escolha **Máquinas modestas** em **Gráficos > Modo de desempenho**.

### 98. Quanto mais eu jogo, mais lento fica

- O Mac pode estar baixando a velocidade por causa do calor, ainda mais um MacBook Air sem ventoinha. Mude para **Silencioso** e compare.
- Pode estar faltando memória e ele está usando o disco. Se a pressão de memória no Monitor de Atividade está amarela ou vermelha, feche outros apps.
- Veja se reiniciar o jogo resolve

O relatório traz memória, CPU e FPS de cada minuto da última sessão, então mandar logo depois de ficar lento ajuda muito.

### 99. O que muda no Wine leve?

Ele tira partes que o jogo quase não usa. Escolha em **Gráficos > Modo de desempenho > Escolher em separado > Tipo de Wine**. O download tem cerca de 56 MB (o normal, uns 295 MB) e economiza cerca de 1 GB de disco. Não aumenta os FPS. Se der problema, volte para **Padrão** quando quiser. O jogo e o login continuam.

### 100. Devo usar o Modo de Jogo do macOS?

O Modo de Jogo dá prioridade ao jogo na CPU e na GPU e diminui o atraso do controle e dos AirPods. O macOS muitas vezes não reconhece jogos do Wine, então **Avançado > Início do jogo e launcher oficial > Ativar o Modo de Jogo do macOS enquanto joga** liga ele só enquanto você joga. A opção só aparece com o Xcode instalado. Não é obrigatório.

### 101. O Mac inteiro continua lento depois que fecho o jogo

Se você usou a opção do Modo de Jogo, ele pode ter ficado ligado, e aí os apps que não estão na frente ficam lentos. Desde a 0.4.8, o launcher confere se ele voltou mesmo e, se não, tenta de novo a cada minuto enquanto estiver aberto. Atualize e deixe o launcher aberto um tempo. Se nunca usou essa opção, feche os processos que sobraram com **Forçar encerramento**.

### 102. Quero liberar espaço no disco

Em **Espaço > Limpeza** você escolhe apagar registros, arquivos temporários e versões antigas do Wine. Não apaga o jogo nem os ajustes. Antes, feche o jogo e o launcher oficial.

Para os registros não acumularem, escolha em **Espaço > Apagar logs e relatórios de problema automaticamente** por quanto tempo e até que tamanho guardar. Vem desligado.

## Wine e ajustes avançados

### 103. O que "Corrigir automaticamente" faz? Apaga meu jogo?

Não apaga o jogo. **Solução de problemas > Corrigir automaticamente** fecha os processos do Wine que sobraram, reinstala o Wine se estiver quebrado e recoloca os ajustes do Windows e os arquivos gráficos. Não dá para usar com o jogo aberto ou baixando. Se algo estiver errado, é o botão que você pode apertar primeiro sem medo.

### 104. O que é "Só verificar"?

**Solução de problemas > Só verificar** olha o Wine, o ambiente Windows, o Rosetta, o macOS, a memória, o motor gráfico, o lugar do jogo, o espaço livre e a internet. Só olha, não muda nada. O que dá para corrigir ganha um botão ao lado.

### 105. Como reinstalo o Wine?

Feche o jogo e o launcher oficial e aperte **Avançado** > Wine > **Reinstalar o Silver Wine**. O jogo, o login e o cache de shaders continuam. **Corrigir automaticamente** é mais rápido, tente primeiro.

### 106. Dá para usar outro Wine ou o CrossOver?

Não há ajuste para isso. Ele usa só o Silver Wine, feito para o Silver Palace. Ele traz correções de comandos, som, discos externos e anti-cheat, então com outro Wine os problemas desta página podem voltar.

### 107. O que é o Wine arm64? É mais rápido?

**Experimental > Wine > Wine arm64 (sem Rosetta)** é uma versão de teste que roda o Wine e os gráficos sem o Rosetta. Por enquanto recomendamos o Wine normal.

- Precisa do macOS 27 ou mais novo.
- Desenha com outro sistema no lugar do D3DMetal. O MetalFX só funciona se você escolher DX11.
- Na primeira vez, preparar os shaders pode demorar muito e engasgar bastante.
- Há risco de banimento, porque não sabemos como o anti-cheat vê isso.

Desligando, o Wine normal volta.

### 108. O que é o tratamento do tpshell? Eu preciso?

Ele fornece substitutos para duas funções do Windows que a proteção do jogo procura (**Experimental > Anticheat**). Se o jogo abre bem, não mexa. Se o anti-cheat achar que é adulteração, sua conta pode ser banida. Vem desligado em instalações novas, mas pode estar ligado para quem usa há mais tempo.

### 109. Quero definir variáveis de ambiente

Coloque `NAME=value` em **Avançado > Variáveis de ambiente**, separadas por espaços, e aperte Return (exemplo: `MTL_HUD_ENABLED=1`). A partir da próxima abertura, o Wine, o launcher oficial e o jogo recebem elas. Em **Adicionar valor sugerido** há valores prontos.

Nomes que o Wine precisa para abrir, como DYLD_*, WINEPREFIX e PATH, não são aceitos. Se o jogo parar de abrir, primeiro esvazie esse campo. Não coloque valores da internet que você não entende.

### 110. Como desinstalo o launcher?

Jogar só o app no Lixo deixa o jogo e o Wine no disco. Use **Avançado > Desinstalar o launcher…**.

- **Remover e manter o jogo**: se reinstalar, você continua jogando de onde parou. As contas salvas, os ajustes do launcher e as cópias de shaders são apagados.
- **Remover tudo, inclusive o jogo**: apaga a pasta de dados inteira. Não dá para desfazer.

As capturas ficam na pasta Imagens. Seu progresso está nos servidores do jogo.

## Usando o launcher

### 111. Fechei a janela, mas o launcher continua aberto

Ele está na barra de menus. Por lá dá para ver o estado e o tempo de jogo, abrir o jogo, tirar capturas, forçar o encerramento e relatar problemas. Para sair de vez, clique no ícone e escolha **Sair do launcher**. Se quiser que ele feche junto com a janela, desligue **Geral > Mostrar ícone na barra de menus**.

### 112. A janela do launcher some quando o jogo começa

Ela vai para o Dock para não atrapalhar e volta quando você sai do jogo. Em **Geral > Quando o jogo fechar** dá para mudar para **Fechar o launcher** ou **Não fazer nada**. Com a última opção, a janela também fica quando o jogo começa.

### 113. Como são medidos o tempo de jogo e a média de FPS?

O tempo de jogo é o que você jogou com este launcher. Fica salvo só neste Mac e não conta Windows nem outros Macs. A média de FPS só conta enquanto a janela do jogo está na frente, sem a tela de título e o login. Para ver os FPS ao vivo, ligue **Gráficos > Tela > Metal HUD (mostra FPS e tempo de GPU)**.

### 114. O fundo pode ser um vídeo?

Ligue **Geral > Usar o vídeo do site oficial como fundo**. Ele baixa o vídeo uma vez do site oficial, guarda neste Mac e pausa enquanto você joga. Desligando, volta a mesma imagem do launcher oficial.

## Relatos e ajuda

### 115. Como relato um problema?

- Aperte **Solução de problemas > Relatar um problema…** logo depois que acontecer.
- Escolha o tipo de problema e escreva o que houve, no idioma que quiser.
- Aperte **Abrir issue no GitHub** e uma página já preenchida abre. Confira e envie.
- Se o relatório for longo demais, aparece um arquivo no Finder. Arraste para o campo do relatório do launcher, no fim da página.

Não escreva só "não funciona". Dizer quando, onde e o que você fez, como "ontem funcionava e desde a atualização trava no aviso", deixa tudo muito mais rápido.

### 116. Não tenho conta no GitHub

Pergunte no [Discord](https://discord.gg/y9mxJv2ctT). Diga o modelo do Mac, a versão do macOS e do launcher, o texto exato da tela e o que já tentou. Você também pode copiar o relatório com **Copiar** na janela de relato. Leia antes de postar.

### 117. O relatório tem dados pessoais?

E-mails, seu nome de usuário, o caminho da sua pasta pessoal e tokens de abertura são escondidos, e as contas salvas nunca vão junto. Ele tem o modelo do Mac, o macOS, os ajustes, os registros recentes e dados de desempenho. As issues do GitHub são públicas, então leia antes de enviar e nunca escreva senhas nem dados da conta. Nada é enviado até você mandar.

### 118. Quando uso o registro de diagnóstico?

Só se o jogo não abre e você não sabe por quê, ou se a gente pedir. Ligue **Solução de problemas > Registro de diagnóstico (deixa o jogo mais lento)**, abra o jogo uma vez para o problema acontecer e envie um relatório. Ele deixa o jogo mais lento e os registros maiores, então desligue depois.

### 119. Onde ficam os registros?

Abra **Registro** na tela principal para ver os mais recentes e aperte **Pasta de registros** lá dentro para ver os arquivos. Não poste os registros brutos em público. **Relatar um problema…** esconde os dados pessoais e é mais seguro.

### 120. Custa alguma coisa? Como posso ajudar?

É grátis. Se alguém estiver vendendo, é golpe. O que mais ajuda é contar como roda aí com **Funciona: compartilhar os resultados do meu Mac**, mandar relatórios detalhados ou melhorar as traduções. Está explicado em [CONTRIBUTING](../CONTRIBUTING.md).

### 121. Não entendo nada, só conserta pra mim

Sinceramente, então jogue em um PC com Windows. Este é um launcher não oficial para Mac, sem suporte oficial, que roda um jogo de Windows com o Wine, então é normal ter problemas. Para corrigir, precisamos que você conte o que aconteceu e envie **Solução de problemas > Relatar um problema…**. Se até isso for demais, o Windows é bem mais fácil e é a escolha certa.

## Ainda não resolveu?

- Envie um relatório com **Solução de problemas > Relatar um problema…** (em qualquer idioma).
- Pergunte na [comunidade do Discord](https://discord.gg/y9mxJv2ctT).
- Problemas conhecidos e outros relatórios: [GitHub Issues](https://github.com/SELCORE/silver-palace-launcher/issues).
