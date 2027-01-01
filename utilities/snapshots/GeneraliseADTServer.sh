#!/bin/sh
#: Name:        GeneraliseADTAutoscaler.sh
#: Path:        utilities/snapshots/GeneraliseADTAutoscaler.sh
#: Purpose:     Hardens and scrubs a Wintersys ADT Autoscaler node into a safe, credential-free
#:              golden image. Wipes cloud CLI/API tokens, S3/datastore credentials, WireGuard keys,
#:              SSH keys/users, runtime state, marks /etc/wintersys-golden-image, and zero-fills free space.
#: Author:      Peter Winter
#: Date:        01/01/2027
#: Version:     1.0
#:
#: Usage:       GeneraliseADTAutoscaler.sh [--yes] [--poweroff]
set -eu
umask 022

if [ -r /home/homedir.dat ]; then
	HOME="$("${CAT:-cat}" /home/homedir.dat)"
	[ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"
elif [ -r /home/buildhome.dat ]; then
	HOME="$("${CAT:-cat}" /home/buildhome.dat)"
	[ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"
else
	HOME="/root"
fi

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

cd /

USERDEL="${USERDEL:-$(command -v userdel 2>/dev/null || "${PRINTF:-printf}" '/usr/sbin/userdel')}"
USERMOD="${USERMOD:-$(command -v usermod 2>/dev/null || "${PRINTF:-printf}" '/usr/sbin/usermod')}"
BLKID="${BLKID:-$(command -v blkid 2>/dev/null || "${PRINTF:-printf}" '/usr/bin/blkid')}"
SYNC="${SYNC:-$(command -v sync 2>/dev/null || "${PRINTF:-printf}" '/usr/bin/sync')}"

FORCE=0
POWEROFF=0

while [ "$#" -gt 0 ]; do
	case "$1" in
		-y|--yes)   FORCE=1; shift ;;
		--poweroff) POWEROFF=1; shift ;;
		*)          "${PRINTF:-printf}" "ERROR: Unknown argument: %s\n" "$1" >&2; exit 1 ;;
	esac
done

die() { "${PRINTF:-printf}" "ERROR: %s\n" "$*" >&2; exit 1; }
log() { "${PRINTF:-printf}" "\n==> %s\n" "$*"; }

[ "$("${ID:-id}" -u)" -eq 0 ] || die "Run as root."

if [ "${FORCE}" -eq 0 ]; then
	"${PRINTF:-printf}" "WARNING: This will scrub autoscaler credentials, cloud API tokens, WireGuard/SSH keys, and lock root. Continue? [y/N]: "
	read -r CONFIRM
	case "${CONFIRM}" in y|Y|yes|YES) ;; *) "${PRINTF:-printf}" "Aborted.\n"; exit 0 ;; esac
fi

log "1. Stopping cron, WireGuard & autoscaler background services cleanly before scrub"
for SVC in cron atd; do
	"${SYSTEMCTL:-systemctl}" stop "${SVC}" >/dev/null 2>&1 || true
done

"${SYSTEMCTL:-systemctl}" list-units --type=service --state=running --no-legend 2>/dev/null | "${AWK:-awk}" '$1 ~ /^wg-quick@/ {print $1}' | while IFS= read -r UNIT
do
	[ -n "${UNIT}" ] && "${SYSTEMCTL:-systemctl}" disable --now "${UNIT}" >/dev/null 2>&1 || true
done

log "2. Scrubbing /root, /home, cloud provider tokens, S3/datastore configs, WireGuard, cron & ADT state"
unset HISTFILE

"${FIND:-find}" /root -mindepth 1 -maxdepth 1 -exec "${RM:-rm}" -rf {} + 2>/dev/null || true
if [ -d /etc/skel ]; then
	"${CP:-cp}" -a /etc/skel/. /root/ 2>/dev/null || true
	"${CHOWN:-chown}" -R root:root /root
	"${CHMOD:-chmod}" 700 /root
fi

"${RM:-rm}" -f /home/homedir.dat /home/buildhome.dat

for USER_DIR in /home/*; do
	[ -e "${USER_DIR}" ] || continue
	USER_NAME="$(basename "${USER_DIR}")"
	"${USERMOD}" -p '!' "${USER_NAME}" >/dev/null 2>&1 || true
	"${USERDEL}" -r -f "${USER_NAME}" >/dev/null 2>&1 || "${RM:-rm}" -rf "${USER_DIR}"
done

"${RM:-rm}" -rf /etc/wireguard/* /var/backups/* /var/mail/* /var/spool/mail/*
"${RM:-rm}" -rf /etc/s3cmd /etc/rclone /etc/aws /etc/doctl /etc/linode-cli /etc/exo /etc/vultr
"${RM:-rm}" -f /var/spool/cron/crontabs/* /etc/cron.d/*wintersys* /etc/profile.d/*wintersys* /etc/wintersys*

if [ -d /etc/ssl/private ]; then
	"${FIND:-find}" /etc/ssl/private -mindepth 1 ! -name 'ssl-cert-snakeoil.key' -exec "${RM:-rm}" -rf {} + 2>/dev/null || true
fi

log "3. Locking root password & enforcing key-only SSH authentication"
"${USERMOD}" -p '!' root >/dev/null 2>&1 || true
if [ -d /etc/ssh/sshd_config.d ]; then
	"${CAT:-cat}" > /etc/ssh/sshd_config.d/99-wintersys-hardening.conf <<'EOF'
PasswordAuthentication no
KbdInteractiveAuthentication no
ChallengeResponseAuthentication no
PermitRootLogin prohibit-password
PubkeyAuthentication yes
EOF
	"${CHMOD:-chmod}" 644 /etc/ssh/sshd_config.d/99-wintersys-hardening.conf
fi

log "4. Resetting cloud-init to auto-detect all supported cloud providers"
if command -v cloud-init >/dev/null 2>&1; then
	"${MKDIR:-mkdir}" -p /etc/cloud/cloud.cfg.d
	"${FIND:-find}" /etc/cloud/cloud.cfg.d -mindepth 1 -maxdepth 1 \
		! -name '05_logging.cfg' -exec "${RM:-rm}" -rf {} + 2>/dev/null || true
	"${CAT:-cat}" > /etc/cloud/cloud.cfg.d/99-wintersys-multicloud.cfg <<'EOF'
preserve_hostname: false
manage_etc_hosts: true
EOF
	"${CHMOD:-chmod}" 644 /etc/cloud/cloud.cfg.d/99-wintersys-multicloud.cfg
fi

log "5. Enforcing UUID root mount in /etc/fstab & GRUB"
ROOT_DEV="$("${AWK:-awk}" '$2 == "/" && $1 !~ /^#/ {print $1; exit}' /etc/fstab || true)"
if [ -n "${ROOT_DEV}" ]; then
	case "${ROOT_DEV}" in
		UUID=*) ;;
		*)
			ROOT_UUID="$("${BLKID}" -s UUID -o value "${ROOT_DEV}" 2>/dev/null || true)"
			[ -n "${ROOT_UUID}" ] && "${SED:-sed}" -i "s|^${ROOT_DEV}[[:space:]]|UUID=${ROOT_UUID} |" /etc/fstab
			;;
	esac
fi

if [ -d /etc/default/grub.d ]; then
	"${FIND:-find}" /etc/default/grub.d -type f -exec "${SED:-sed}" -i 's/^GRUB_DISABLE_LINUX_UUID=true/GRUB_DISABLE_LINUX_UUID=false/' {} + 2>/dev/null || true
fi
if [ -f /etc/default/grub ]; then
	"${SED:-sed}" -i 's/^GRUB_DISABLE_LINUX_UUID=true/GRUB_DISABLE_LINUX_UUID=false/' /etc/default/grub
	if ! "${GREP:-grep}" -q 'net.ifnames=0' /etc/default/grub; then
		"${SED:-sed}" -i 's/^GRUB_CMDLINE_LINUX="\([^"]*\)"/GRUB_CMDLINE_LINUX="\1 net.ifnames=0 biosdevname=0"/' /etc/default/grub
		"${SED:-sed}" -i 's/GRUB_CMDLINE_LINUX=" /GRUB_CMDLINE_LINUX="/' /etc/default/grub
	fi
fi
command -v update-grub >/dev/null 2>&1 && update-grub >/dev/null 2>&1 || true

log "6. Removing provider-specific static network configs & firewall rules"
if [ -d /etc/netplan ]; then
	"${FIND:-find}" /etc/netplan -mindepth 1 -maxdepth 1 -name '*.yaml' -exec "${RM:-rm}" -f {} + 2>/dev/null || true
fi
if [ -d /etc/network/interfaces.d ]; then
	"${FIND:-find}" /etc/network/interfaces.d -mindepth 1 -maxdepth 1 -exec "${RM:-rm}" -f {} + 2>/dev/null || true
fi
"${RM:-rm}" -f /etc/udev/rules.d/70-persistent-net.rules
"${RM:-rm}" -rf /var/lib/dhcp/* /var/lib/NetworkManager/*.lease
command -v ufw >/dev/null 2>&1 && ufw --force reset >/dev/null 2>&1 || true

log "7. Scrubbing machine-id, SSH host keys, journald binary logs, caches & histories"
: > /etc/machine-id
if [ -f /var/lib/dbus/machine-id ]; then
	"${RM:-rm}" -f /var/lib/dbus/machine-id
	"${LN:-ln}" -sf /etc/machine-id /var/lib/dbus/machine-id
fi

"${RM:-rm}" -f /etc/ssh/ssh_host_*
"${RM:-rm}" -rf /tmp/* /var/tmp/* /var/cache/apt/archives/*.deb /var/lib/apt/lists/*
"${RM:-rm}" -rf /var/log/journal/* /run/log/journal/* /root/.mysql_history /root/.psql_history
"${FIND:-find}" /var/log -type f -exec truncate -s 0 {} + 2>/dev/null || true

log "8. Resetting cloud-init state for clean first boot on target provider"
if command -v cloud-init >/dev/null 2>&1; then
	cloud-init clean --logs --seed >/dev/null 2>&1 || "${RM:-rm}" -rf /var/lib/cloud/*
fi

log "9. Running strict pre-publish security audit, marking golden image & zero-filling free blocks"
UNLOCKED_ACCOUNTS="$("${AWK:-awk}" -F: '$2 !~ /^(\*|!)/ {print $1}' /etc/shadow 2>/dev/null || true)"
[ -z "${UNLOCKED_ACCOUNTS}" ] || die "SECURITY AUDIT FAILED: Unlocked or empty password hashes in /etc/shadow for: ${UNLOCKED_ACCOUNTS}"

LEFTOVER_KEYS="$("${FIND:-find}" / -xdev ! -path '/usr/lib/python3/dist-packages/fail2ban/tests/*' \( -name 'authorized_keys' -o -name 'authorized_keys2' -o -name '.s3cfg' -o -name '.htpasswd' -o -name 'ssh_host_*' -o \( -name '*.pem' -path '/etc/letsencrypt/*' \) \) 2>/dev/null || true)"
[ -z "${LEFTOVER_KEYS}" ] || die "SECURITY AUDIT FAILED: Sensitive key/credential files remain: ${LEFTOVER_KEYS}"

LEFTOVER_DAT="$("${FIND:-find}" /root /home /tmp /var/tmp -maxdepth 3 -name '*.dat' 2>/dev/null || true)"
[ -z "${LEFTOVER_DAT}" ] || die "SECURITY AUDIT FAILED: ADT .dat state files remain: ${LEFTOVER_DAT}"

: > /etc/wintersys-golden-image
"${CHMOD:-chmod}" 644 /etc/wintersys-golden-image

log "Zero-filling unused disk blocks for compact snapshot compression"
"${DD:-dd}" if=/dev/zero of=/zero.fill bs=1M >/dev/null 2>&1 || true
"${SYNC}"
"${RM:-rm}" -f /zero.fill
"${SYNC}"
command -v fstrim >/dev/null 2>&1 && fstrim -av >/dev/null 2>&1 || true
"${SYNC}"

log "Security audit PASSED. Golden image marked at /etc/wintersys-golden-image."

if [ "${POWEROFF}" -eq 1 ]; then
	log "Powering off cleanly..."
	"${SYSTEMCTL:-systemctl}" poweroff
fi
