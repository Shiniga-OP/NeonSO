rm -rf neon
cp -rf /storage/emulated/0/pacotes/neon/ $HOME
cd neon
rm -rf .git
make limpar
pgrep -f "termux-x11 :0" > /dev/null || (termux-x11 :0 > /dev/null 2>&1 &)
sleep 2
make "${@:-qemu}"
cd ../
cp b.sh /storage/emulated/0/pacotes/neon/
cp neon/qemu.log /storage/emulated/0/pacotes/neon/
cp neon/debug.log /storage/emulated/0/pacotes/neon/
cp neon/debug32.log /storage/emulated/0/pacotes/neon/

