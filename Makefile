# bootloader, kernel e programas em FPB(fpbc)
FPBC=fpbc
OBJCOPY=objcopy
# grava o .bss zerado dentro do binário: placa real não entrega a memória zerada
ZERAR_BSS=--set-section-flags .bss=alloc,load,contents
# arm64-virt, ou arm32-virt quando chamado por "make qemu32"
ALVO=arm64-virt
# -O0 ou -O1
OTIMIZACAO=-O1
TELA=gtk
# começo da RAM, igual ao RAM_INICIO do plataforma.fpb
RAM_BASE=0x40000000
somar=$(shell printf '0x%x' $$(( $(RAM_BASE) + $(1) )))
# endereço onde o QEMU carrega o bootloader.bin
BASE_BOOTLOADER=$(call somar,0x100000)
# o kernel é carregado em 0x40200000, o corpo começa depois do cabeçalho NE de 32 bytes
BASE_KERNEL=$(call somar,0x200020)
# os programas rodam em 0x46000000, com o mesmo cabeçalho NE
BASE_PROGRAMA=$(call somar,0x6000020)
# programas que vão para o disco, um arquivo programas/nome.fpb cada
PROGRAMAS=nc ola argumentos retangulo

BOOTLOADER_FONTES= \
	boot/boot.fpb

KERNEL_FONTES= \
	nucleo/kernel.fpb

# o fpbc monta e linka sozinho: "inicio" vai no primeiro endereço(-base)
bootloader.elf: $(BOOTLOADER_FONTES)
	$(FPBC) boot/boot.fpb --alvo $(ALVO) -base $(BASE_BOOTLOADER) $(OTIMIZACAO) -s $@

bootloader.bin: bootloader.elf
	$(OBJCOPY) -O binary $(ZERAR_BSS) $< $@

kernel.elf: $(KERNEL_FONTES)
	$(FPBC) nucleo/kernel.fpb --alvo $(ALVO) -base $(BASE_KERNEL) $(OTIMIZACAO) -s $@
	@echo "entrada do kernel(tem que ser $(BASE_KERNEL)):" `od -A n -t x4 -j 24 -N 4 $@`

kernel.corpo: kernel.elf
	$(OBJCOPY) -O binary $(ZERAR_BSS) $< $@

# cabeçalho NE(32 bytes): assinatura "NE\0\1", tamanho total, entrada, versão e reservados
kernel.bin: kernel.corpo
	tam=$$(( $$(stat -c%s kernel.corpo) + 32 )); \
	printf 'NE\000\001' > $@; \
	for i in 0 8 16 24; do printf "\\$$(printf %03o $$(( (tam >> i) & 255 )))" >> $@; done; \
	for i in 0 8 16 24 32 40 48 56; do printf "\\$$(printf %03o $$(( ($(BASE_KERNEL) >> i) & 255 )))" >> $@; done; \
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
	$(OBJCOPY) -O binary $(ZERAR_BSS) $< $@

# mesmo cabeçalho NE do kernel, com entrada BASE_PROGRAMA
$(PROGRAMAS:%=%.bin): %.bin: %.corpo
	tam=$$(( $$(stat -c%s $<) + 32 )); \
	printf 'NE\000\001' > $@; \
	for i in 0 8 16 24; do printf "\\$$(printf %03o $$(( (tam >> i) & 255 )))" >> $@; done; \
	for i in 0 8 16 24 32 40 48 56; do printf "\\$$(printf %03o $$(( ($(BASE_PROGRAMA) >> i) & 255 )))" >> $@; done; \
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
	@test `stat -c%s bootloader.bin` -le 262144 || { echo "bootloader passou do setor 512"; exit 1; }
	@test `stat -c%s kernel.bin` -le 524288 || { echo "kernel passou do setor 1536"; exit 1; }
	dd if=/dev/zero of=$@ bs=512 count=4096 2>/dev/null
	dd if=bootloader.bin of=$@ bs=512 conv=notrunc 2>/dev/null
	dd if=kernel.bin of=$@ bs=512 seek=512 conv=notrunc 2>/dev/null
	dd if=programas.tar of=$@ bs=512 seek=1536 conv=notrunc 2>/dev/null
	@echo "Disco criado. Verificando setor 512:"
	@dd if=disco.img bs=512 skip=512 count=1 2>/dev/null | od -x | head -3

limpar:
	rm -f bootloader.elf bootloader.bin \
		kernel.elf kernel.corpo kernel.bin \
		$(PROGRAMAS:%=%.elf) $(PROGRAMAS:%=%.corpo) $(PROGRAMAS:%=%.bin) \
		programas.tar disco.img alto.dtb
	rm -rf raiz

QEMU_COMUM= \
	-machine virt,virtualization=on \
	-cpu cortex-a53 \
	-m 128M \
	-device loader,file=bootloader.bin,addr=$(BASE_BOOTLOADER),cpu-num=0 \
	-drive if=none,file=disco.img,format=raw,id=hd0 \
	-device virtio-blk-device,drive=hd0 \
	-device virtio-gpu-device,xres=1920,yres=1200 \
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
		-device virtio-gpu-device,xres=1920,yres=1200 \
		-device virtio-keyboard-device \
		-global virtio-mmio.force-legacy=false \
		-serial stdio \
		-d guest_errors -D debug32.log \
		-display $(TELA)

# teste da carga fora do endereço padrão(só ARM64): tudo 1 GB acima, com uma árvore dizendo que a RAM começa lá
QEMU_ALTO=$(subst -m 128M,-m 2G,$(subst addr=$(BASE_BOOTLOADER),addr=0x80100000,$(QEMU_COMUM)))

qemu-alto: disco.img
	qemu-system-aarch64 -machine virt,virtualization=on,dumpdtb=alto.dtb -cpu cortex-a53 -m 2G
	fdtput -t x alto.dtb /memory@40000000 reg 0 80000000 0 40000000
	DISPLAY=:0 qemu-system-aarch64 $(QEMU_ALTO) \
		-device loader,file=alto.dtb,addr=0x80000000,force-raw=on \
		-display $(TELA)

.PHONY: limpar qemu qemu32 qemu-alto
