# Neon
- versão 0.0.6

Meu bootloader + kernel feito em FPB.

## Feito

* Bootloader que carrega o kernel e salta direto para ele.
* Troca de EL2 para EL1(`eret`), liberando temporizador e contador físicos.
* Carregamento do kernel pelo disco VirtIO(formato NE).
* Vetores de exceção configurados.
* Tela de erro grave com classe da exceção, código de falha, endereço, instrução e estado.
* MMU ativada(identidade, com cache de dados e de instruções; vídeo e DMA sem cache).
* GICv2 configurado, com tratamento de IRQ.
* Temporizador virtual(100 batidas por segundo).
* Console em tela de 128x96 caracteres.
* Alocador de páginas(pares, blocos de 4 KB a 2 MB) e `malocar` em cima dele.
* Processos em EL0, cada um com 2 MB e tabela de páginas própria, com troca pelo temporizador.
* Chamadas de sistema com os números do Linux(ARM64 e ARM32).
* Programas carregados pelo nome, de um arquivo `tar` no disco.
* NC em EL0.
* Vídeo para programas pelo dispositivo `/disp/video`: obter o tamanho, mapear o quadro e atualizar uma área.
* Primeira etapa própria no Allwinner A33: relógios, RAM DDR3, energia(AXP223) e tela LCD.
* Sistema completo no tablet A33: carga do kernel pelo microSD, toque, teclado na tela e NC.
* Programas NE versão 2 com bibliotecas e módulos do kernel(compilados pelo `Makefile` só em ARM64).
* Área de trabalho com janela, menu, temas, ponteiro e carga da bateria.
* Arquivos: criar, ler, escrever e apagar.
* Atualização do sistema com dois espaços(A e B), CRC32 e número de sequência.

# Arquiteturas suportadas:
* ARM64.
* ARM32.

# Placas

| Placa | Estado |
|-------|--------|
| QEMU `virt`(ARM64 e ARM32) | sistema |
| Tablet Allwinner A33(Multilaser M7S), ARM32 | sistema, com teclado na tela |

## Drivers

1. Terminal virt UART.
2. Disco VirtIO(virtio-blk).
3. Vídeo virtio-gpu(tamanho da tela, 32 bits).
4. Teclado virtio-input(ABNT2, consulta direta).
5. Quadrobuffer(`simple-framebuffer` da árvore de dispositivos).
6. A33, primeira etapa: RAM, gravação de um setor no microSD, AXP223 e LCD paralelo 800x480.
7. A33: leitura do microSD(MMC0, 1 bit, sem DMA).
8. A33: I2C(TWI0, 100 kHz, sem interrupção).
9. Toque Silead GSL1680, por consulta.
10. Teclado na tela, usado quando não há outro teclado.
11. Ponteiro VirtIO.
12. A33: RSB.

## Bibliotecas

* Escritor de texto em tela(UTF-8, letras acentuadas aparecem sem acento).
* Fonte padrão 8x8(caracteres 32 a 126).

## Compilar

| Comando | Resultado |
|---------|-----------|
| `make qemu` | ARM64 no QEMU |
| `make qemu32` | ARM32 no QEMU(rodar `make limpar` antes) |
| `make qemu-alto` | ARM64 com a carga fora do endereço padrão |
| `make allwinner.bin` | primeira etapa do A33(apagar antes se mudar algo fora de `boot/`) |
| `make neon.dtb` | árvore de dispositivos do tablet |
| `make gravar ler` | programas do Termux que gravam e leem o cartão |
| `make limpar` | apaga os binários gerados pelo sistema do QEMU |

## Tablet A33

Para compilar tudo:

```
make limpar
rm -f allwinner.bin
make allwinner.bin neon.dtb kernel.bin programas.tar modulos.tar ALVO=arm32-virt
```

Os arquivos precisam estar em `~/neon` no Termux.

1. `bash gravar.sh`: grava a primeira etapa, a árvore, o kernel, os módulos e os programas no microSD, confere e zera o setor 62. A saída fica em `gravar.log`.
2. Ligue o tablet com o cartão. A tela mostra faixas coloridas e quatro tempos em ms(cartão e RAM em cima, energia e tela embaixo). Embaixo de tudo, o número do chip(1667) e a RAM em MB.
3. `bash ler.sh`: lê o resultado no setor 62 e apaga.

**Atenção:** se alguma partição começar antes do fim do que é gravado, o `gravar` apaga o setor 0, e com ele a tabela de partições. Use um cartão sem dados importantes.

Cartão GPT é recusado, e também cartão formatado direto, sem tabela de partições.

| Setor do cartão | Conteúdo |
|-----------------|----------|
| 16 | primeira etapa(no máximo 46 setores) |
| 62 | resultado: etapa(1 entrou, 2 relógios, 3 RAM, 4 tela), chip, RAM, exceção e energia |
| 100 | árvore de dispositivos(até 4 KB) |
| 512 | kernel(até 1 MB) |
| depois do kernel | módulos(até 64 KB) |
| depois dos módulos | programas(até 2 MB) |

O quadro da tela fica em `0x41000000`, 800x480, `x8r8g8b8`, 3200 bytes por linha.

As partes de RAM, energia e tela foram adaptadas do U-Boot(GPL-2.0+).

### Toque e teclado

O teclado ocupa os 40% de baixo da tela. O toque é ajustado no nó `touchscreen@40` do `neon.dts`:

| Propriedade | Uso |
|-------------|-----|
| `pino-ph` | pino PH que liga o chip |
| `inverter-x`, `inverter-y` | 1 inverte o eixo |
| `touchscreen-size-x`, `touchscreen-size-y` | valor cru do chip na borda final. Sem elas, vale o tamanho da tela. No M7S, X = 960 |
| `toque-min-x`, `toque-min-y` | valor cru do chip na borda zero(padrão 0) |
| `ajuste-y` | pixels somados ao Y da tela |

## Comandos

### NeonComando

O kernel inicia o shell como primeiro processo.

| Comando | Ação |
|---------|------|
| `ajuda` | lista os comandos |
| `versao` | versão do Neon Comando(0.0.1) |
| `eco <texto>` | repete o texto |
| `tempo` | segundos desde a inicialização |
| `sair` | encerra o NC. Sem processos restantes, o sistema para |
| `<programa> [argumentos]` | executa o programa do disco e espera ele terminar |

Uma linha aceita até 127 bytes e 16 palavras.

## Programas

| Programa | O que faz |
|----------|-----------|
| `nc` | Neon Comando |
| `ola` | mostra o número do processo 5 vezes, com meio segundo de intervalo |
| `argumentos` | mostra os argumentos recebidos |
| `retangulo` | pinta um retângulo vermelho no meio da tela e espera 3 segundos |
| `area` | área de trabalho e gerenciador de janelas, até 4 abertas |
| `contador`, `relogio`, `pintura` | programas com janela, abertos pelos ícones da `area` |
| `atualizar` | instala a imagem que está na área de atualização |
| `memoria` | testa a memória compartilhada |

## Chamadas de sistema

| Nome | ARM64 | ARM32 | Observação |
|------|-------|-------|------------|
| ler | 63 | 3 | console: 1 byte por vez. Teclado: eventos de 8 bytes. Bloqueia até ter o que ler |
| escrever | 64 | 4 | console: UART e tela |
| abrir | 56 | 322 | arquivos e dispositivos de `/disp`, até 16 descritores por processo |
| apagar | 35 | 328 | apaga um arquivo |
| fechar | 57 | 6 | |
| controlar(`ioctl`) | 29 | 54 | vídeo, console, teclado, ponteiro e sistema |
| mapear | 222 | 192 | memória anônima(área de 512 KB por processo) ou o quadro de vídeo |
| desmapear | 215 | 91 | não devolve a memória |
| sair | 93, 94 | 1, 248 | |
| dormir | 101 | 162 | |
| relógio | 113 | 263 | |
| ceder | 124 | 158 | |
| PID, TID | 172, 178 | 20, 224 | |
| clone | 220 | 120 | só como cópia do processo(`fork`). O filho herda os descritores |
| executar | 221 | 11 | nome do programa e vetor de argumentos(argv), sem envp |
| esperar | 260 | 114 | |
| aleatório | 278 | 384 | |

Os erros voltam como código negativo.

## Dispositivos

| Nome | Uso |
|------|-----|
| `/disp/console` | UART e tela. Já vem aberto nos descritores 0, 1 e 2 |
| `/disp/teclado` | eventos crus: tipo(2 bytes), código(2 bytes) e valor(4 bytes: 0 soltou, 1 apertou, 2 repetindo) |
| `/disp/video` | mapear o quadro(32 bits) e controlar |
| `/disp/ponteiro` | posição e botão do ponteiro |
| `/disp/memoria` | memória compartilhada: 8 objetos de até 16 MB, em blocos de 2 MB |

| Comando de vídeo | Argumento |
|------------------|-----------|
| `0x4E01` atualizar | 4 longos: x, y, largura, altura |
| `0x4E02` obter o tamanho | recebe 3 longos: largura, altura, bytes por linha |

| Outros comandos | Uso |
|-----------------|-----|
| `0x4301` | saber se há tecla no console |
| `0x4302` | limpar o console |
| `0x4401` | desligar |
| `0x4402` | obter a bateria, de 0 a 100 |
| `0x4403` | obter a sequência da imagem iniciada |
| `0x4404` | gravar um setor no espaço livre |
| `0x4405` | ler um setor da imagem nova |
| `0x4406` | encerrar um filho |
| `0x4B01` | mostrar ou esconder o teclado na tela |
| `0x5001` | obter o ponteiro |

O argumento de controlar precisa apontar para 32 bytes válidos.

## Argumentos

`executar(nome, argv)`: `argv` é um vetor de endereços de textos terminado em 0, ou 0 para nenhum argumento. Até 32 argumentos e cerca de 3,8 KB de texto. O kernel copia tudo para a última página do bloco do processo(`ARGS_PAGINA`), e a pilha começa logo abaixo:

| Posição | Conteúdo |
|---------|----------|
| 0 | argc(8 bytes) |
| 8 | argv[0] a argv[argc-1], depois 0 |
| 272 | textos, cada um terminado em 0 |

Os programas leem com `arg_contar()` e `arg_obter(i)`, de `biblis/args.fpb`. Por convenção, `argv[0]` é o nome do programa.

## Disco do QEMU

| Setor | Conteúdo |
|-------|----------|
| 0 | bootloader(até o setor 511) |
| 5120 a 6143 | área de arquivos |
| 6144 | espaço A |
| 14336 | espaço B |
| 22528 | área de atualização(`make enviar`) |

Cada espaço tem o kernel(completado até o setor), os módulos e os programas, nos dois últimos casos em `tar` no formato `ustar`. Tamanho máximo: 8192 setores. No cabeçalho, a posição 20 guarda o CRC32, a 24 o tamanho e a 28 a sequência.

Para criar um programa, faça `sistema/programas/nome.fpb` e coloque `nome` em `PROGRAMAS` no `Makefile`.

## Formato NE

Cabeçalho de 32 bytes, seguido do código:

| Posição | Tamanho | Conteúdo |
|---------|---------|----------|
| 0 | 4 bytes | assinatura `N`, `E`, 0, 1 |
| 4 | 4 bytes | tamanho total em bytes, com o cabeçalho |
| 8 | 8 bytes | endereço de entrada |
| 16 | 4 bytes | versão |
| 20 | 12 bytes | reservados |

O kernel é carregado em `0x40200000`.

## Mapa de memória

Valores da máquina `virt`. Os endereços dos dispositivos vêm da árvore de dispositivos.

| Endereço | Uso |
|----------|-----|
| `0x08000000` | GIC(distribuidor) |
| `0x08010000` | GIC(interface da CPU) |
| `0x09000000` | UART |
| `0x0a000000` | dispositivos VirtIO(32 slots de 512 bytes) |
| `0x40100000` | bootloader |
| `0x40200000` | kernel |
| `0x44000000` | quadro de vídeo(4 MB) |
| `0x44400000` | DMA(2 MB, sem cache) |
| `0x45000000` | heap(16 MB) |
| `0x46000000` | bloco do programa de usuário(2 MB) |
| `0x46200000` a `0x48000000` | alocador de páginas |
| `0x7c000000` | onde o programa vê um quadro maior que 4 MB(sem RAM) |

Cada processo vê a própria memória em `0x46000000`(2 MB): programa no começo, área de `mapear` em 1 MB, pilha no topo e, na última página, os argumentos.

MMU: bloco de 1 GB em `0x00000000` para dispositivos e blocos de 2 MB em `0x40000000` para RAM.

## Estrutura

```
plataforma.fpb endereços da placa e escolha de placa e CPU
cartao.fpb acesso ao microSD pelo Termux
gravar.fpb e ler.fpb gravam a primeira etapa e leem o resultado
boot/
    carregador/ comum a todas as famílias: carga do kernel(NE) e registradores
    familias/
        virt/ QEMU
        allwinner/
            entrada.fpb primeira etapa
            chips/a33.fpb relógios
            ram.fpb RAM DDR3
            sd.fpb grava o resultado no microSD
            axp223.fpb chip de energia
            tela.fpb LCD e temporizador da primeira etapa
            luz.fpb teste antigo da luz de fundo
nucleo/
    kernel.fpb
    chamadas/ chamadas de sistema
    cpu/ contrato da CPU, com arm32/ e arm64/
    drivers/ disco, vídeo, teclado, UART, I2C, toque, árvore de dispositivos, virtio/ e allwinner/
    entrada/ entrada do núcleo
    memoria/ páginas, `malocar` e RAM
    processos/ processos, escalonador e carga de programas
sistema/
    biblis/ args, linha e sistema
    programas/ nc, ola, argumentos, retangulo, area e atualizar
    teclado/ ABNT2 e teclado na tela
    tela/ cores, fonte, gráficos, texto e UTF-8
```

Para outra CPU: crie `nucleo/cpu/<arq>/` com as mesmas funções `cpu_*` e `mmu_*`, defina a macro da CPU em `plataforma.fpb` e acrescente um `#senaose` nos três arquivos de `nucleo/cpu/`.

## Limitações

* No A33 não há UART: as mensagens do kernel saem na tela.
* No A33 o microSD é somente leitura pelo kernel.
* Um núcleo de processador.
* No máximo 16 processos.
* Cada processo tem um bloco fixo de 2 MB.
* Desmapear não devolve a memória.
* Sem processo pronto, os dispositivos são consultados a cada 10 ms.
* Registradores de ponto flutuante não são salvos na troca de processo.
* Pilhas fixas: 16 KB no bootloader, 64 KB no kernel.
