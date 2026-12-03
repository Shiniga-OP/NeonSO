# Neon
- versão 0.0.2

Meu bootloader + kernel feito em FPB.

## Feito

* Bootloader com linha de comando mínimo pela UART.
* Troca de EL2 para EL1(`eret`), liberando temporizador e contador físicos.
* Carregamento do kernel pelo disco VirtIO(formato NE).
* Vetores de exceção configurados.
* Tela de erro grave com classe da exceção, código de falha, endereço, instrução e estado.
* Chamada de sistema tratada.
* MMU ativada(identidade, sem cache).
* GICv2 configurado, com tratamento de IRQ.
* Temporizador virtual(1 batida por segundo).
* Console em tela de 128x96 caracteres.

## Drivers

1. Terminal virt UART.
2. Disco VirtIO(virtio-blk).
3. Vídeo Virt-GPU(1024x768, 32 bits).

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

### Kernel

| Tecla | Ação |
|-------|------|
| `r`, `g`, `b` | pinta a tela de vermelho, verde ou azul |
| `q` | desenha um retângulo branco |
| `x` | dispara uma chamada de sistema |
| `y` | lê um endereço sem mapeamento(testa a tela de erro grave) |

## Formato NE

Cabeçalho de 512 bytes no setor 64 do disco, seguido do kernel:

| Posição | Tamanho | Conteúdo |
|---------|---------|----------|
| 0 | 4 bytes | assinatura `N`, `E`, `0`, `1` |
| 4 | 4 bytes | tamanho do kernel em bytes |
| 8 | 8 bytes | endereço de entrada |

O kernel é carregado em `0x40200000`.

## Mapa de memória

| Endereço | Uso |
|----------|-----|
| `0x08000000` | GIC(distribuidor) |
| `0x08010000` | GIC(interface da CPU) |
| `0x09000000` | UART |
| `0x0a000000` | dispositivos VirtIO(32 slots de 512 bytes) |
| `0x40200000` | kernel |
| `0x44000000` | quadro de vídeo |

MMU: bloco de 1 GB em `0x00000000` para dispositivos e bloco de 1 GB em `0x40000000` para RAM.

## Estrutura

```
boot.fpb             bootloader
nucleo/
    kernel.fpb       kernel
    excecoes.fpb     vetores e tela de erro grave
    mmu.fpb          MMU
    gic.fpb          GICv2 e IRQ
    temporizador.fpb temporizador virtual
drivers/virt/
    terminal.fpb     UART
    disco.fpb        VirtIO disco
    video.fpb        Virt-GPU
biblis/
    texto.fpb        escritor de texto em tela
    fonte.fpb        fonte padrão
```

## Limitações

* Só ARM64 e só a máquina `virt`.
* MMU sem cache.
* Pilhas fixas: 16 KB no bootloader, 64 KB no kernel.
