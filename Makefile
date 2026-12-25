# bootloader, kernel e programas em FPB(fpbc)
FPBC=fpbc
OBJCOPY=objcopy
# arm64-virt, ou arm32-virt quando chamado por "make qemu32"
ALVO=arm64-virt
# -O0 ou -O1
OTIMIZACAO=-O1
TELA=gtk
# endereço onde o QEMU carrega o bootloader.bin
BASE_BOOTLOADER=0x40100000
# o kernel é carregado em 0x40200000, o corpo começa depois do cabeçalho NE de 32 bytes
BASE_KERNEL=0x40200020
# os programas rodam em 0x46000000, com o mesmo cabeçalho NE
BASE_PROGRAMA=0x46000020
# programas que vão para o disco, um arquivo programas/nome.fpb cada
PROGRAMAS=nc ola argumentos

BOOTLOADER_FONTES= \
	boot/boot.fpb

KERNEL_FONTES= \
	nucleo/kernel.fpb

# o fpbc monta e linka sozinho: "inicio" vai no primeiro endereço(-base)
bootloader.elf: $(BOOTLOADER_FONTES)
	$(FPBC) boot/boot.fpb --alvo $(ALVO) -base $(BASE_BOOTLOADER) $(OTIMIZACAO) -s $@

bootloader.bin: bootloader.elf
	$(OBJCOPY) -O binary $< $@

kernel.elf: $(KERNEL_FONTES)
	$(FPBC) nucleo/kernel.fpb --alvo $(ALVO) -base $(BASE_KERNEL) $(OTIMIZACAO) -s $@
	@echo "entrada do kernel(tem que ser $(BASE_KERNEL)):" `od -A n -t x4 -j 24 -N 4 $@`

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

$(PROGRAMAS:%=%.elf): %.elf: sistema/programas/%.fpb
	$(FPBC) $< --alvo $(ALVO) -base $(BASE_PROGRAMA) $(OTIMIZACAO) -s $@
	@echo "entrada de $@(tem que ser $(BASE_PROGRAMA)):" `od -A n -t x4 -j 24 -N 4 $@`

$(PROGRAMAS:%=%.corpo): %.corpo: %.elf
	$(OBJCOPY) -O binary $< $@

# mesmo cabeçalho NE do kernel, com entrada 0x46000020
$(PROGRAMAS:%=%.bin): %.bin: %.corpo
	tam=$$(( $$(stat -c%s $<) + 32 )); \
	printf 'NE\000\001' > $@; \
	for i in 0 8 16 24; do printf "\\$$(printf %03o $$(( (tam >> i) & 255 )))" >> $@; done; \
	printf '\040\000\000\106\000\000\000\000' >> $@; \
	printf '\001\000\000\000' >> $@; \
	head -c 12 /dev/zero >> $@; \
	cat $< >> $@

# tar no formato ustar, com cada programa pelo nome
programas.tar: $(PROGRAMAS:%=%.bin)
	rm -rf raiz
	mkdir raiz
	for p in $(PROGRAMAS); do cp $$p.bin raiz/$$p; done
	tar --format=ustar -cf $@ -C raiz $(PROGRAMAS)

disco.img: bootloader.bin kernel.bin programas.tar
	@echo "=== criando disco ==="
	@echo "Tamanho do bootloader:" `stat -c%s bootloader.bin` "bytes"
	@echo "Tamanho do kernel:" `stat -c%s kernel.bin` "bytes"
	dd if=/dev/zero of=$@ bs=512 count=4096 2>/dev/null
	dd if=bootloader.bin of=$@ bs=512 conv=notrunc 2>/dev/null
	dd if=kernel.bin of=$@ bs=512 seek=64 conv=notrunc 2>/dev/null
	dd if=programas.tar of=$@ bs=512 seek=1024 conv=notrunc 2>/dev/null
	@echo "Disco criado. Verificando setor 64:"
	@dd if=disco.img bs=512 skip=64 count=1 2>/dev/null | od -x | head -3

limpar:
	rm -f bootloader.elf bootloader.bin \
		kernel.elf kernel.corpo kernel.bin \
		$(PROGRAMAS:%=%.elf) $(PROGRAMAS:%=%.corpo) $(PROGRAMAS:%=%.bin) \
		programas.tar disco.img
	rm -rf raiz

QEMU_COMUM= \
	-machine virt,virtualization=on \
	-cpu cortex-a53 \
	-m 128M \
	-device loader,file=bootloader.bin,addr=$(BASE_BOOTLOADER),cpu-num=0 \
	-drive if=none,file=disco.img,format=raw,id=hd0 \
	-device virtio-blk-device,drive=hd0 \
	-device virtio-gpu-device \
	-device virtio-keyboard-device \
	-global virtio-mmio.force-legacy=false \
	-serial stdio \
	-d guest_errors -D debug.log

# tela no termux-x11(DISPLAY=:0), logs no terminal
qemu: disco.img
	DISPLAY=:0 qemu-system-aarch64 $(QEMU_COMUM) -display $(TELA)

# o mesmo sistema em ARM32. Rodar depois de "make limpar", senão sobram binários do ARM64
qemu32: ALVO=arm32-virt
qemu32: disco.img
	DISPLAY=:0 qemu-system-arm -machine virt -cpu cortex-a15 -m 128M \
		-kernel bootloader.elf \
		-drive if=none,file=disco.img,format=raw,id=hd0 \
		-device virtio-blk-device,drive=hd0 \
		-device virtio-gpu-device \
		-device virtio-keyboard-device \
		-global virtio-mmio.force-legacy=false \
		-serial stdio \
		-d guest_errors -D debug32.log \
		-display $(TELA)

.PHONY: limpar qemu qemu32
