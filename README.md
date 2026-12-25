# Neon
- versão 0.0.2

Meu bootloader + kernel feito em FPB.

## Feito

* Bootloader com linha de comando mínima pela UART.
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
* Chamadas de sistema no padrão Linux ARM64.
* Programas carregados pelo nome, de um arquivo `tar` no disco.
* NC em EL0.

# Arquiteturas suportadas:
* ARM64.
* ARM32.

## Drivers

1. Terminal virt UART.
2. Disco VirtIO(virtio-blk).
3. Vídeo Virt-GPU(1024x768, 32 bits).
4. Teclado virtio-input(ABNT2, consulta direta).

## Bibliotecas

* Escritor de texto em tela(UTF-8, letras acentuadas aparecem sem acento).
* Fonte padrão 8x8(caracteres 32 a 126).

## Comandos

### Bootloader

| Tecla | Ação |
|-------|------|
| `a` | lista os comandos |
| `s` | status do bootloader |
| `e` | carrega e executa o kernel |

### NeonComando

O kernel inicia o shell como primeiro processo.

| Comando | Ação |
|---------|------|
| `ajuda` | lista os comandos |
| `versao` | versão do sistema |
| `eco <texto>` | repete o texto |
| `tempo` | segundos desde a inicialização |
| `sair` | encerra o NC e vai para o console do núcleo |
| nome de programa | executa o programa do disco e espera ele terminar |

### Console do núcleo

Aparece quando o NC termina ou não é encontrado.

| Comando | Ação |
|---------|------|
| `ajuda` | lista os comandos |
| `versao` | versão do kernel |
| `limpar` | limpa a tela |
| `eco <texto>` | repete o texto |
| `fundo <cor>` | muda a cor do fundo |
| `letra <cor>` | muda a cor da letra |
| `tempo` | segundos desde a inicialização |
| `memoria` | memória livre |
| `memteste` | aloca e libera blocos |
| `usuario` | inicia o shell de novo |
| `svc` | chamada de sistema de teste |
| `falha` | lê um endereço sem mapeamento(testa a tela de erro grave) |

## Chamadas de sistema

| Número | Nome | Observação |
|--------|------|------------|
| 63 | ler | só o descritor 0, 1 byte por vez |
| 64 | escrever | UART e tela |
| 93, 94 | sair | |
| 101 | dormir | |
| 113 | relógio | |
| 124 | ceder | |
| 172, 178 | PID, TID | |
| 215 | desmapear | não devolve a memória |
| 220 | clone | só como cópia do processo(`fork`) |
| 221 | executar | nome do programa e vetor de argumentos(argv), sem envp |
| 222 | mapear | área de 512 KB por processo |
| 260 | esperar | |
| 278 | aleatório | |

## Argumentos

`executar(nome, argv)`: `argv` é um vetor de endereços de textos terminado em 0, ou 0 para nenhum argumento. Até 32 argumentos e cerca de 3,8 KB de texto. O kernel copia tudo para a última página do bloco do processo(`ARGS_PAGINA`), e a pilha começa logo abaixo:

| Posição | Conteúdo |
|---------|----------|
| 0 | argc(8 bytes) |
| 8 | argv[0] a argv[argc-1], depois 0 |
| 272 | textos, cada um terminado em 0 |

Os programas leem com `arg_contar()` e `arg_obter(i)`, de `biblis/args.fpb`. Por convenção, `argv[0]` é o nome do programa.

## Disco

| Setor | Conteúdo |
|-------|----------|
| 0 | bootloader |
| 64 | kernel(NE) |
| 1024 | programas, em um `tar` no formato `ustar` |

Para criar um programa, faça `programas/nome.fpb` e coloque `nome` em `PROGRAMAS` no `Makefile`.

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

| Endereço | Uso |
|----------|-----|
| `0x08000000` | GIC(distribuidor) |
| `0x08010000` | GIC(interface da CPU) |
| `0x09000000` | UART |
| `0x0a000000` | dispositivos VirtIO(32 slots de 512 bytes) |
| `0x40200000` | kernel |
| `0x44000000` | quadro de vídeo(4 MB) |
| `0x44400000` | DMA(2 MB) |
| `0x46200000` a `0x48000000` | alocador de páginas |

Cada processo vê a própria memória em `0x46000000`(2 MB): programa no começo, área de `mapear` em 1 MB, pilha no topo e, na última página, os argumentos.

MMU: bloco de 1 GB em `0x00000000` para dispositivos e blocos de 2 MB em `0x40000000` para RAM.

## Estrutura

```
boot.fpb bootloader
carga.fpb carga do kernel(NE) pelo bootloader, sobre qualquer Disco
plataforma.fpb endereços da placa e escolha de placa e CPU
nucleo/
    kernel.fpb kernel
    cpu/
        cpu.fpb contrato da CPU(funções cpu_*)
        supervisor.fpb contrato da MMU e das exceções, só do kernel
        partida.fpb inicio, pilha inicial e salto para o kernel
        arm64/
            cpu_arm64.fpb registradores, interrupções, quadro de exceção
            partida_arm64.fpb inicio e troca de EL2 para EL1
            mmu_arm64.fpb MMU e espaços de endereços
            excecoes_arm64.fpb vetores e tela de erro grave
            gic_v2.fpb GICv2 e IRQ
            temporizador_arm64.fpb temporizador virtual
    memoria/
        paginas.fpb alocador de páginas
        memoria.fpb malocar e mliberar
    processos/
        processos.fpb processos e carga de programas
    chamadas/
        chamadas.fpb chamadas de sistema
    console/
        interpretador.fpb console do núcleo
programas/
    nc.fpb comandos
    ola.fpb programa de teste
    argumentos.fpb mostra os argumentos recebidos
drivers/
    terminal.fpb interface Uart e texto
    disco.fpb interface Disco
    video.fpb interface Video
    teclado.fpb interface Teclado e tradução ABNT2
    uart/
        pl011.fpb UART PL011
    virtio/
        virtio.fpb transporte virtio-mmio comum
        disco_virtio.fpb virtio-blk
        video_virtio.fpb virtio-gpu
        teclado_virtio.fpb virtio-input
biblis/
    texto.fpb escritor de texto em tela
    entrada.fpb entrada unificada(UART e teclado)
    fonte.fpb fonte padrão
    graficos.fpb pixels e retângulos
    sistema.fpb chamadas de sistema e texto para programas de usuário
    args.fpb argumentos do programa
```

Para outra CPU: crie `nucleo/cpu/<arq>/` com as mesmas funções `cpu_*` e `mmu_*`, defina a macro da CPU em `plataforma.fpb` e acrescente um `#senaose` nos três arquivos de `nucleo/cpu/`.

## Limitações

* Só ARM64 e só a máquina `virt`, com 128 MB.
* Um núcleo de processador.
* No máximo 8 processos.
* Registradores de ponto flutuante não são salvos na troca de processo.
* Sistema de arquivos só para carregar programas, somente leitura.
* Disco e código carregado sem manutenção de cache para placa real.
* Pilhas fixas: 16 KB no bootloader, 64 KB no kernel.
