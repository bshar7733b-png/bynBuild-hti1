#!/usr/bin/env bash
# =============================================================================
#  سيرفر OpenVPN خاص بك — مجاني تماماً على أي VPS مجاني (Oracle Free / Google e2-micro)
#  الاستخدام:  sudo bash setup-openvpn.sh
#  المخرجات:   /root/client.ovpn   →  استوردها في التطبيق (زر استيراد .ovpn)
# =============================================================================
set -e

if [ "$(id -u)" != "0" ]; then
  echo "شغّل السكربت بـ root:  sudo bash $0"
  exit 1
fi

PORT="${PORT:-1194}"
PROTO="${PROTO:-udp}"
CLIENT="${CLIENT:-phone}"

echo "==> تحديث الحزم"
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y openvpn easy-rsa curl iptables-persistent

echo "==> تجهيز شهادات easy-rsa"
rm -rf /etc/openvpn/easy-rsa
make-cadir /etc/openvpn/easy-rsa
cd /etc/openvpn/easy-rsa

cat > vars <<'VARS'
set_var EASYRSA_ALGO           ec
set_var EASYRSA_CURVE          secp384r1
set_var EASYRSA_DIGEST         "sha512"
set_var EASYRSA_CA_EXPIRE      3650
set_var EASYRSA_CERT_EXPIRE    3650
VARS

./easyrsa init-pki
./easyrsa --batch build-ca nopass
./easyrsa --batch build-server-full server nopass
./easyrsa --batch gen-dh
./easyrsa --batch build-client-full "$CLIENT" nopass
openvpn --genkey secret ta.key

echo "==> كتابة إعداد السيرفر"
mkdir -p /etc/openvpn/server
cp pki/ca.crt pki/issued/server.crt pki/private/server.key pki/dh.pem ta.key /etc/openvpn/server/

IFACE="$(ip -4 route ls default | awk '/default/ {print $5; exit}')"

cat > /etc/openvpn/server/server.conf <<CONF
port $PORT
proto $PROTO
dev tun
topology subnet
server 10.8.0.0 255.255.255.0
server-ipv6 fd42:42:42:42::/64
ifconfig-ipv6 fd42:42:42:42::1 fd42:42:42:42::2/64
ca ca.crt
cert server.crt
key server.key
dh dh.pem
tls-auth ta.key 0
cipher AES-256-GCM
auth SHA512
tls-version-min 1.2
user nobody
group nogroup
persist-key
persist-tun
keepalive 10 60
push "redirect-gateway def1 bypass-dhcp"
push "redirect-gateway ipv6"
push "dhcp-option DNS 1.1.1.1"
push "dhcp-option DNS 9.9.9.9"
push "block-outside-dns"
duplicate-cn
verb 3
explicit-exit-notify 1
CONF

echo "==> تشغيل التوجيه و NAT"
echo 'net.ipv4.ip_forward=1'            >  /etc/sysctl.d/99-openvpn.conf
echo 'net.ipv6.conf.all.forwarding=1'   >> /etc/sysctl.d/99-openvpn.conf
sysctl --system >/dev/null

iptables -t nat -C POSTROUTING -s 10.8.0.0/24 -o "$IFACE" -j MASQUERADE 2>/dev/null || \
  iptables -t nat -A POSTROUTING -s 10.8.0.0/24 -o "$IFACE" -j MASQUERADE
ip6tables -t nat -C POSTROUTING -s fd42:42:42:42::/64 -o "$IFACE" -j MASQUERADE 2>/dev/null || \
  ip6tables -t nat -A POSTROUTING -s fd42:42:42:42::/64 -o "$IFACE" -j MASQUERADE
netfilter-persistent save >/dev/null 2>&1 || true

systemctl enable --now openvpn-server@server
sleep 2

echo "==> بناء ملف العميل"
PUBIP="$(curl -4 -s --max-time 8 ifconfig.me || true)"
[ -z "$PUBIP" ] && PUBIP="YOUR_SERVER_IP"

cat > /root/client.ovpn <<OVPN
client
dev tun
proto $PROTO
remote $PUBIP $PORT
resolv-retry infinite
nobind
persist-key
persist-tun
remote-cert-tls server
cipher AES-256-GCM
auth SHA512
tls-version-min 1.2
verb 3
<ca>
$(cat /etc/openvpn/server/ca.crt)
</ca>
<cert>
$(openssl x509 -in /etc/openvpn/easy-rsa/pki/issued/$CLIENT.crt)
</cert>
<key>
$(cat /etc/openvpn/easy-rsa/pki/private/$CLIENT.key)
</key>
<tls-auth>
$(cat /etc/openvpn/server/ta.key)
</tls-auth>
key-direction 1
OVPN

if command -v ufw >/dev/null 2>&1; then
  ufw allow "$PORT"/"$PROTO" >/dev/null 2>&1 || true
fi

echo
echo "=============================================="
echo " تم ✅  سيرفرك جاهز على $PUBIP:$PORT"
echo " ملف الاتصال: /root/client.ovpn"
echo " استورده في التطبيق: زر (استيراد .ovpn) → الصق المحتوى."
echo " أضف عميلاً جديداً:  cd /etc/openvpn/easy-rsa && ./easyrsa build-client-full اسم_جديد nopass"
echo "=============================================="
