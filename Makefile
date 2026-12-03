# bootloader e kernel em FPB(fpbc)
FPBC=fpbc
OBJCOPY=objcopy
# -O0 ou -O1
OTIMIZACAO=-O0
TELA=gtk
# endereço onde o QEMU carrega o bootloader.bin
BASE_BOOTLOADER=0x40100000
# o kernel é carregado em 0x40200000, o corpo começa depois do cabeçalho NE de 32 bytes
BASE_KERNEL=0x40200020

BOOTLOADER_FONTES= \
	boot.fpb

KERNEL_FONTES= \
	nucleo/kernel.fpb

# o fpbc monta e linka sozinho: "inicio" vai no primeiro endereço(-base)
bootloader.elf: $(BOOTLOADER_FONTES)
	$(FPBC) boot.fpb --alvo arm64-virt -base $(BASE_BOOTLOADER) $(OTIMIZACAO) -s $@

bootloader.bin: bootloader.elf
	$(OBJCOPY) -O binary $< $@

kernel.elf: $(KERNEL_FONTES)
	$(FPBC) nucleo/kernel.fpb --alvo arm64-virt -base $(BASE_KERNEL) $(OTIMIZACAO) -s $@

kernel.corpo: kernel.elf
	$(OBJCOPY) -O binary $< $@

# cabeçalho NE(32 bytes): assinatura "NE\0\1", tamanho total, entrada, versão e reservados
kernel.bin: kernel.corpo
	tam=$$(( $$(stat -c%s kernel.corpo) + 32 )); \
	printf 'NE\000\001' > $@; \
	for i in 0 8 16 24; do printf "\\$$(printf %03o $$(( (tam >> i) & 255 )))" >> $@; done; \
	printf '\040\000\040\100\000\000\000\000' >> $@; \
	printf '\001\000\000\000' >> $@; \
	head -c 12 /dev/zero >> $@; \
	cat kernel.corpo >> $@
	@echo "=== kernel info ==="
	@echo "Tamanho do kernel:"
	@stat -c%s kernel.bin
	@echo "Cabeçalho (hex):"
	@od -t x1 kernel.bin | head -3

disco.img: bootloader.bin kernel.bin
	@echo "=== criando disco ==="
	@echo "Tamanho do bootloader:" `stat -c%s bootloader.bin` "bytes"
	@echo "Tamanho do kernel:" `stat -c%s kernel.bin` "bytes"
	dd if=/dev/zero of=$@ bs=512 count=2048 2>/dev/null
	dd if=bootloader.bin of=$@ bs=512 conv=notrunc 2>/dev/null
	dd if=kernel.bin of=$@ bs=512 seek=64 conv=notrunc 2>/dev/null
	@echo "Disco criado. Verificando setor 64:"
	@dd if=disco.img bs=512 skip=64 count=1 2>/dev/null | od -x | head -3

limpar:
	rm -f bootloader.elf bootloader.bin \
		kernel.elf kernel.corpo kernel.bin \
		disco.img

QEMU_COMUM= \
	-machine virt,virtualization=on \
	-cpu cortex-a53 \
	-m 128M \
	-device loader,file=bootloader.bin,addr=$(BASE_BOOTLOADER),cpu-num=0 \
	-drive if=none,file=disco.img,format=raw,id=hd0 \
	-device virtio-blk-device,drive=hd0 \
	-device virtio-gpu-device \
	-global virtio-mmio.force-legacy=false \
	-serial stdio \
	-d guest_errors -D debug.log

# tela no termux-x11(DISPLAY=:0), logs no terminal
qemu: disco.img
	DISPLAY=:0 qemu-system-aarch64 $(QEMU_COMUM) -display $(TELA)

.PHONY: limpar qemu
