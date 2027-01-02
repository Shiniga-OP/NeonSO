# boot/familias/allwinner/familia.mk
ALVO_allwinner=arm32-virt
# make PLACA=nome escolhe a pasta em placas/
PLACA ?= m7s
DIR_PLACA=boot/familias/allwinner/placas/$(PLACA)
# setor do cartão
POS_allwinner=16

# o "-asm" guarda a montagem, e o fpb-ld fecha a imagem com "-egon"
allwinner.bin: $(shell find boot -name '*.fpb')
	rm -f entrada.asm $(DIR_PLACA)/entrada.asm
	$(FPBC) $(DIR_PLACA)/entrada.fpb --alvo $(ALVO_allwinner) $(OTIMIZACAO) -asm -s allwinner.tmp
	a=entrada.asm; test -f $$a || a=$(DIR_PLACA)/entrada.asm; $(FPB_AS) $$a -s allwinner.o
	$(FPB_LD) -egon -e inicio allwinner.o -s $@
	rm -f allwinner.tmp

# rodam no Termux: gravam o SPL no cartão e leem o resultado
gravar ler puxar: %: %.fpb cartao.fpb
	$(FPBC) $< --alvo arm64-android $(OTIMIZACAO) -s $@

# árvore de dispositivos do tablet
neon.dtb: $(DIR_PLACA)/neon.dts
	dtc -I dts -O dtb -o $@ $<

# esta regra não vira o alvo padrão do "make"
.DEFAULT_GOAL :=
