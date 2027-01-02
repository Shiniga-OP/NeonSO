# bootloader, kernel e programas em FPB(fpbc)
FPBC=fpbc
OBJCOPY=objcopy
# grava o .bss zerado dentro do binário: placa real não entrega a memória zerada
ZERAR_BSS=--set-section-flags .bss=alloc,load,contents
# arm64-virt, ou arm32-virt quando chamado por "make qemu32"
ALVO=arm64-virt
# -O0 ou -O1
OTIMIZACAO=-O2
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
PROGRAMAS=nc ola argumentos retangulo area atualizar memoria contador relogio pintura calibrar

# NE versão 2, só em ARM64. Bibliotecas em sistema/biblis/nome.fpb, programas em sistema/programas/nome.fpb
# exemplo: BIBLIS_NE=estrela, PROGRAMAS_NE=prog e LIGAR_prog=estrela
BIBLIS_NE=
PROGRAMAS_NE=
FPB_AS=fpb-as
FPB_LD=fpb-ld
# módulos do kernel em nucleo/drivers/virtio/nome.fpb, só em ARM64
MODULOS_VIRTIO=teclado_virtio.ne video_virtio.ne ponteiro_virtio.ne
MODULOS_SUNXI=toque_sunxi.ne video_sunxi.ne
MODULOS=$(MODULOS_VIRTIO) $(MODULOS_SUNXI)
NE=$(BIBLIS_NE:%=%.ne) $(PROGRAMAS_NE:%=%.ne)

include $(wildcard boot/familias/*/familia.mk)

# qualquer fonte mudado recompila, por causa dos "#incluir"
FONTES=$(shell find boot nucleo sistema -name '*.fpb') plataforma.fpb Makefile

# o fpbc monta e linka sozinho: "inicio" vai no primeiro endereço(-base)
bootloader.elf: $(FONTES)
	$(FPBC) boot/familias/virt/entrada.fpb --alvo $(ALVO_virt) -base $(BASE_virt) $(OTIMIZACAO) -s $@

bootloader.bin: bootloader.elf
	$(OBJCOPY) -O binary $(ZERAR_BSS) $< $@

kernel.elf: $(FONTES)
	$(FPBC) nucleo/kernel.fpb --alvo $(ALVO) -base $(BASE_KERNEL) $(OTIMIZACAO) -s $@
	@echo "entrada do kernel:" `od -A n -t x4 -j 24 -N 4 $@`

kernel.corpo: kernel.elf
	$(OBJCOPY) -O binary $(ZERAR_BSS) $< $@

# cabeçalho NE(32 bytes): assinatura "NE\0\1", tamanho total, entrada, versão e reservados
kernel.bin: kernel.corpo
	tam=$$(( $$(stat -c%s kernel.corpo) + 32 )); \
	printf 'NE\000\001' > $@; \
	for i in 0 8 16 24; do printf "\\$$(printf %03o $$(( (tam >> i) & 255 )))" >> $@; done; \
	ent=0x$$(od -A n -t x4 -j 24 -N 4 kernel.elf | tr -d ' '); \
	for i in 0 8 16 24 32 40 48 56; do printf "\\$$(printf %03o $$(( (ent >> i) & 255 )))" >> $@; done; \
	printf '\001\000\000\000' >> $@; \
	head -c 12 /dev/zero >> $@; \
	cat kernel.corpo >> $@
	@echo "=== kernel info ==="
	@echo "Tamanho do kernel:"
	@stat -c%s kernel.bin
	@echo "Cabeçalho (hex):"
	@od -t x1 kernel.bin | head -3

$(PROGRAMAS:%=%.elf): %.elf: sistema/programas/%.fpb $(FONTES)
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

# gera o .asm com o fpbc e monta: $(1) = fonte, $(2) = nome
# o "-" é porque o fpbc ainda tenta ligar um .so e falha quando há "#ligar"
define montar
rm -f $(2).asm $(1:.fpb=.asm)
-$(FPBC) $(1) --alvo $(ALVO) $(OTIMIZACAO) -asm -s $(2).tmp
a=$(2).asm; test -f $$a || a=$(1:.fpb=.asm); $(FPB_AS) $$a -s $(2).o
rm -f $(2).tmp
endef

$(MODULOS_VIRTIO): %.ne: nucleo/drivers/virtio/%.fpb $(FONTES)
	$(call montar,$<,$*)
	$(FPB_LD) -ne -so $*.o -s $@

$(MODULOS_SUNXI): %.ne: nucleo/drivers/allwinner/%.fpb $(FONTES)
	$(call montar,$<,$*)
	$(FPB_LD) -ne -so $*.o -s $@

$(BIBLIS_NE:%=%.ne): %.ne: sistema/biblis/%.fpb $(FONTES)
	$(call montar,$<,$*)
	$(FPB_LD) -ne -so $*.o -s $@

# as bibliotecas de cada programa vão em LIGAR_nome
$(PROGRAMAS_NE:%=%.ne): %.ne: sistema/programas/%.fpb $(BIBLIS_NE:%=%.ne) $(FONTES)
	$(call montar,$<,$*)
	$(FPB_LD) -ne -e inicio $*.o -L. $(LIGAR_$*:%=-l%) -s $@

# tar no formato ustar, com cada programa pelo nome
programas.tar: $(PROGRAMAS:%=%.bin) $(NE)
	rm -rf raiz
	mkdir raiz
	for p in $(PROGRAMAS); do cp $$p.bin raiz/$$p; done
	for p in $(NE); do cp $$p raiz/$$p; done
	tar --format=ustar -cf $@ -C raiz $(PROGRAMAS) $(NE)

# módulos do kernel, lidos pelo bootloader. -T /dev/null: tar vazio se não há nenhum
modulos.tar: $(MODULOS)
	tar --format=ustar -cf $@ $(or $(strip $(MODULOS)),-T /dev/null)
	
# grava o número $(1) em 4 bytes na posição $(2) do arquivo $@
gravar32=for i in 0 8 16 24; do printf "\\$$(printf %03o $$(( ($(1) >> i) & 255 )))"; done | dd of=$@ bs=1 seek=$(2) conv=notrunc 2>/dev/null

# conteúdo de um espaço: kernel completado até o setor, módulos e programas
# posição 20: CRC32(o gzip já calcula), 24: tamanho, 28: sequência
sistema.esp: kernel.bin modulos.tar programas.tar
	cp kernel.bin $@
	truncate -s %512 $@
	cat modulos.tar programas.tar >> $@
	test $$(stat -c%s $@) -le $$(( 8192 * 512 )) || { echo "o sistema não cabe no espaço"; exit 1; }
	tam=$$(stat -c%s $@); $(call gravar32,tam,24)
	$(call gravar32,1,28)
	gzip -c $@ | tail -c 8 | head -c 4 > $@.crc
	dd if=$@.crc of=$@ bs=1 seek=20 conv=notrunc 2>/dev/null
	rm $@.crc

disco.img: bootloader.bin sistema.esp
	@echo "=== criando disco ==="
	@echo "Tamanho do bootloader:" `stat -c%s bootloader.bin` "bytes"
	@echo "Tamanho do kernel:" `stat -c%s kernel.bin` "bytes"
	@test `stat -c%s bootloader.bin` -le 262144 || { echo "bootloader passou do setor 512"; exit 1; }
	# zera só o sistema(setores 0 a 5119). A área de arquivos(5120 a 6143) continua
	dd if=/dev/zero of=$@ bs=512 count=5120 conv=notrunc 2>/dev/null
	truncate -s $$(( 30720 * 512 )) $@
	dd if=bootloader.bin of=$@ bs=512 conv=notrunc 2>/dev/null
	# espaço A no setor 6144, B no 14336
	dd if=sistema.esp of=$@ bs=512 seek=6144 conv=notrunc 2>/dev/null
	dd if=sistema.esp of=$@ bs=512 seek=14336 conv=notrunc 2>/dev/null
	@echo "Disco criado. Verificando setor 6144:"
	@dd if=disco.img bs=512 skip=6144 count=1 2>/dev/null | od -x | head -3

# põe a imagem nova na área de atualização, sem refazer o disco. Rodar com o QEMU fechado
enviar: sistema.esp
	dd if=sistema.esp of=disco.img bs=512 seek=22528 conv=notrunc 2>/dev/null

# o disco.img fica, pra não perder os arquivos
limpar:
	rm -f bootloader.elf bootloader.bin \
		kernel.elf kernel.corpo kernel.bin \
		$(PROGRAMAS:%=%.elf) $(PROGRAMAS:%=%.corpo) $(PROGRAMAS:%=%.bin) \
		$(NE) $(BIBLIS_NE:%=%.o) $(PROGRAMAS_NE:%=%.o) $(BIBLIS_NE:%=%.asm) $(PROGRAMAS_NE:%=%.asm) \
		programas.tar modulos.tar sistema.esp alto.dtb \
		$(MODULOS) $(MODULOS:.ne=.o) $(MODULOS:.ne=.asm) $(MODULOS_VIRTIO:%.ne=nucleo/drivers/virtio/%.asm) $(MODULOS_SUNXI:%.ne=nucleo/drivers/allwinner/%.asm)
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
	-device virtio-tablet-device \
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
		-device virtio-tablet-device \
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

# ferramentas que rodam no Termux, um arquivo nome.fpb cada
FERRAMENTAS=ler_script

$(FERRAMENTAS): %: %.fpb
	$(FPBC) $< --alvo arm64-android $(OTIMIZACAO) -s $@

.PHONY: enviar limpar qemu qemu32 qemu-alto
