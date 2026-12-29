#!/bin/bash
# Installe libmpv et ffmpeg pour les essais. Les paquets restent en cache (dossier ~/debs) : le serveur d'Ubuntu
# répond parfois très lentement, et un essai ne doit pas échouer pour ça.
D=$HOME/debs; mkdir -p $D/partial
pret() { ldconfig -p | grep -q libmpv.so.2 && command -v ffmpeg >/dev/null; }
pret && exit 0
if ls $D/*.deb >/dev/null 2>&1; then sudo dpkg -i $D/*.deb >/dev/null 2>&1; pret && { echo "moteur : du cache"; exit 0; }; rm -f $D/*.deb; fi
for i in 1 2 3 4 5; do
  [ $i = 2 ] && sudo sed -i 's#http://azure.archive.ubuntu.com#http://archive.ubuntu.com#g; s#^mirror+file.*mirrors.txt#http://archive.ubuntu.com/ubuntu/#' /etc/apt/sources.list /etc/apt/sources.list.d/* /etc/apt/apt-mirrors.txt 2>/dev/null
  sudo timeout -k 5 $((40 + i * 20)) sh -c "dpkg --configure -a; apt-get update -qq -o Acquire::http::Timeout=10 && apt-get -o DPkg::Lock::Timeout=30 -o Acquire::http::Timeout=10 -o Acquire::Retries=3 -o APT::Keep-Downloaded-Packages=true -o Dir::Cache::archives=$D install -y -qq libmpv2 ffmpeg" >/dev/null 2>&1
  pret && { sudo chown -R $USER $D; sudo rm -rf $D/lock $D/partial; echo "moteur : installé"; exit 0; }
  sudo pkill -9 apt-get; sleep 4
done
echo "moteur vidéo impossible à installer"; exit 1
