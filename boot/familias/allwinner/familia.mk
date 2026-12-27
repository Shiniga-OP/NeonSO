# boot/familias/allwinner/familia.mk
ALVO_allwinner=arm32-virt
# setor do cartão
POS_allwinner=16

# o "-asm" guarda a montagem, e o fpb-ld fecha a imagem com "-egon"
allwinner.bin: $(shell find boot -name '*.fpb')
	rm -f entrada.asm boot/familias/allwinner/entrada.asm
	$(FPBC) boot/familias/allwinner/entrada.fpb --alvo $(ALVO_allwinner) $(OTIMIZACAO) -asm -s allwinner.tmp
	a=entrada.asm; test -f $$a || a=boot/familias/allwinner/entrada.asm; $(FPB_AS) $$a -s allwinner.o
	$(FPB_LD) -egon -e inicio allwinner.o -s $@
	rm -f allwinner.tmp

# rodam no Termux: gravam o SPL no cartão e leem o resultado
gravar ler: %: %.fpb cartao.fpb
	$(FPBC) $< --alvo arm64-android $(OTIMIZACAO) -s $@

# árvore de dispositivos do tablet
neon.dtb: boot/familias/allwinner/neon.dts
	dtc -I dts -O dtb -o $@ $<

# esta regra não vira o alvo padrão do "make"
.DEFAULT_GOAL :=
