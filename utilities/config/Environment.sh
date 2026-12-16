#!/bin/sh
#: Name:        Environment.sh
#: Purpose:     Centralized POSIX binary path resolution for The Wintersys Agile Deployment Toolkit.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       . "${HOME}/utilities/config/Environment.sh"
###################################################################################
# License Agreement:
# This file is part of The Wintersys Agile Deployment Toolkit.
# The Agile Deployment Toolkit is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
# The Agile Deployment Toolkit is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
# You should have received a copy of the GNU General Public License
# along with The Agile Deployment Toolkit.  If not, see <http://gnu.org>.
############################################################################
# ------------------------------------------------------------------------------
# Global Execution Mode Overrides (Fail-Fast & Debug Tracing)
# ------------------------------------------------------------------------------
# 1. Fail-Fast Override: disables `set -e` when a user needs to bypass a non-fatal hurdle
if [ -f "${HOME}/runtime/DISABLE_FAIL_FAST" ] 
then
	set +e
else
	set -e
fi

# 2. Debug Trace Override: enables `set -x` across all scripts without editing files
if [ -f "${HOME}/runtime/ENABLE_DEBUG_TRACET" ] 
then
	set -x
fi

export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

APT="$(command -v apt 2>/dev/null || printf '/usr/bin/apt')"
APTITUDE="$(command -v aptitude 2>/dev/null || printf '/usr/bin/aptitude')"
APT_GET="$(command -v apt-get 2>/dev/null || printf '/usr/bin/apt-get')"
ARIA2C="$(command -v aria2c 2>/dev/null || printf '/usr/sbin/aria2c')"
ATOPSAR="$(command -v atopsar 2>/dev/null || printf '/usr/bin/atopsar')"
AWK="$(command -v awk 2>/dev/null || printf '/usr/bin/awk')"
BASE64="$(command -v base64 2>/dev/null || printf '/usr/bin/base64')"
BASENAME="$(command -v basename 2>/dev/null || printf '/usr/bin/basename')"
BASH="$(command -v bash 2>/dev/null || printf '/usr/bin/bash')"
CAT="$(command -v cat 2>/dev/null || printf '/bin/cat')"
CHATTR="$(command -v chattr 2>/dev/null || printf '/usr/bin/chattr')"
CHMOD="$(command -v chmod 2>/dev/null || printf '/bin/chmod')"
CHOWN="$(command -v chown 2>/dev/null || printf '/bin/chown')"
CLAMSCAN="$(command -v clamscan 2>/dev/null || printf '/usr/bin/clamscan')"
CLOUD_INIT="$(command -v cloud-init 2>/dev/null || printf '/usr/bin/cloud-init')"
CP="$(command -v cp 2>/dev/null || printf '/bin/cp')"
CRONTAB="$(command -v crontab 2>/dev/null || printf '/usr/bin/crontab')"
CURL="$(command -v curl 2>/dev/null || printf '/usr/bin/curl')"
CUT="$(command -v cut 2>/dev/null || printf '/usr/bin/cut')"
DATE="$(command -v date 2>/dev/null || printf '/bin/date')"
DF="$(command -v df 2>/dev/null || printf '/usr/bin/df')"
DHCLIENT="$(command -v dhclient 2>/dev/null || printf '/usr/sbin/dhclient')"
DIRNAME="$(command -v dirname 2>/dev/null || printf '/usr/bin/dirname')"
DPKG="$(command -v dpkg 2>/dev/null || printf '/usr/bin/dpkg')"
EAT_MY_DATA="$(command -v eatmydata 2>/dev/null || printf '/usr/bin/eatmydata')"
ECHO="$(command -v echo 2>/dev/null || printf '/bin/echo')"
ELINKS="$(command -v elinks 2>/dev/null || printf '/usr/bin/elinks')"
EXO="$(command -v exo 2>/dev/null || printf '/usr/bin/exo')"
EXPR="$(command -v expr 2>/dev/null || printf '/usr/bin/expr')"
FGREP="$(command -v fgrep 2>/dev/null || printf '/usr/bin/fgrep')"
FIND="$(command -v find 2>/dev/null || printf '/usr/bin/find')"
FOLD="$(command -v fold 2>/dev/null || printf '/usr/bin/fold')"
FRESHCLAM="$(command -v freshclam 2>/dev/null || printf '/usr/bin/freshclam')"
FUSER="$(command -v fuser 2>/dev/null || printf '/usr/bin/fuser')"
GIT="$(command -v git 2>/dev/null || printf '/usr/bin/git')"
GO="$(command -v go 2>/dev/null || printf '/usr/bin/go')"
GREP="$(command -v grep 2>/dev/null || printf '/bin/grep')"
GZIP="$(command -v gzip 2>/dev/null || printf '/bin/gzip')"
HEAD="$(command -v head 2>/dev/null || printf '/usr/bin/head')"
HOSTNAME="$(command -v hostname 2>/dev/null || printf '/usr/bin/hostname')"
ID="$(command -v id 2>/dev/null || printf '/usr/bin/id')"
INOTIFYWAIT="$(command -v inotifywait 2>/dev/null || printf '/usr/bin/inotifywait')"
INSTALL="$(command -v install 2>/dev/null || printf '/usr/bin/install')"
IP6TABLES="$(command -v ip6tables 2>/dev/null || printf '/usr/sbin/ip6tables')"
IPTABLES="$(command -v iptables 2>/dev/null || printf '/usr/sbin/iptables')"
JQ="$(command -v jq 2>/dev/null || printf '/usr/bin/jq')"
KILL="$(command -v kill 2>/dev/null || printf '/usr/bin/kill')"
LN="$(command -v ln 2>/dev/null || printf '/bin/ln')"
LS="$(command -v ls 2>/dev/null || printf '/bin/ls')"
LYNX="$(command -v lynx 2>/dev/null || printf '/usr/bin/lynx')"
MAIL="$(command -v mail 2>/dev/null || printf '/usr/bin/mail')"
MAKE="$(command -v make 2>/dev/null || printf '/usr/bin/make')"
MKDIR="$(command -v mkdir 2>/dev/null || printf '/bin/mkdir')"
MKPASSWD="$(command -v mkpasswd 2>/dev/null || printf '/usr/bin/mkpasswd')"
MKTEMP="$(command -v mktemp 2>/dev/null || printf '/bin/mktemp')"
MOUNT="$(command -v mount 2>/dev/null || printf '/usr/bin/mount')"
MV="$(command -v mv 2>/dev/null || printf '/bin/mv')"
NALA="$(command -v nala 2>/dev/null || printf '/usr/bin/nala')"
NETFILTER_PERSISTENT="$(command -v netfilter-persistent 2>/dev/null || printf '/usr/sbin/netfilter-persistent')"
NICE="$(command -v nice 2>/dev/null || printf '/usr/bin/nice')"
NMCLI="$(command -v nmcli 2>/dev/null || printf '/usr/bin/nmcli')"
OPENSSL="$(command -v openssl 2>/dev/null || printf '/usr/bin/openssl')"
PINKY="$(command -v pinky 2>/dev/null || printf '/usr/bin/pinky')"
PIPX="$(command -v pipx 2>/dev/null || printf '/usr/bin/pipx')"
PRINTF="$(command -v printf 2>/dev/null || printf '/usr/bin/printf')"
PS="$(command -v ps 2>/dev/null || printf '/bin/ps')"
PWD="$(command -v pwd 2>/dev/null || printf '/usr/bin/pwd')"
PYTHON="$(command -v python 2>/dev/null || printf '/usr/bin/python')"
PYTHON3="$(command -v python3 2>/dev/null || printf '/usr/bin/python3')"
RCLONE="$(command -v rclone 2>/dev/null || printf '/usr/bin/rclone')"
RM="$(command -v rm 2>/dev/null || printf '/bin/rm')"
RMDIR="$(command -v rmdir 2>/dev/null || printf '/bin/rmdir')"
RUN="$(command -v run 2>/dev/null || printf '/usr/bin/run')"
S3CMD="$(command -v s3cmd 2>/dev/null || printf '/usr/bin/s3cmd')"
S5CMD="$(command -v s5cmd 2>/dev/null || printf '/usr/bin/s5cmd')"
SAR="$(command -v sar 2>/dev/null || printf '/usr/bin/sar')"
SED="$(command -v sed 2>/dev/null || printf '/bin/sed')"
SENDEMAIL="$(command -v sendemail 2>/dev/null || printf '/usr/bin/sendemail')"
SHA256SUM="$(command -v sha256sum 2>/dev/null || printf '/usr/bin/sha256sum')"
SHUF="$(command -v shuf 2>/dev/null || printf '/usr/bin/shuf')"
SHUTDOWN="$(command -v shutdown 2>/dev/null || printf '/usr/sbin/shutdown')"
SLEEP="$(command -v sleep 2>/dev/null || printf '/bin/sleep')"
SNAP="$(command -v snap 2>/dev/null || printf '/usr/bin/snap')"
SORT="$(command -v sort 2>/dev/null || printf '/usr/bin/sort')"
SSH="$(command -v ssh 2>/dev/null || printf '/usr/bin/ssh')"
SSHD="$(command -v sshd 2>/dev/null || printf '/usr/sbin/sshd')"
STAT="$(command -v stat 2>/dev/null || printf '/usr/bin/stat')"
SUDO="$(command -v sudo 2>/dev/null || printf '/usr/bin/sudo')"
SYSTEMCTL="$(command -v systemctl 2>/dev/null || printf '/usr/bin/systemctl')"
TAIL="$(command -v tail 2>/dev/null || printf '/usr/bin/tail')"
TAR="$(command -v tar 2>/dev/null || printf '/bin/tar')"
TEE="$(command -v tee 2>/dev/null || printf '/usr/bin/tee')"
TOUCH="$(command -v touch 2>/dev/null || printf '/bin/touch')"
TR="$(command -v tr 2>/dev/null || printf '/bin/tr')"
UFW="$(command -v ufw 2>/dev/null || printf '/usr/sbin/ufw')"
UNIQ="$(command -v uniq 2>/dev/null || printf '/usr/bin/uniq')"
UNZIP="$(command -v unzip 2>/dev/null || printf '/usr/bin/unzip')"
VULTR="$(command -v vultr 2>/dev/null || printf '/usr/bin/vultr')"
VULTR_CLI="$(command -v vultr-cli 2>/dev/null || printf '/usr/bin/vultr-cli')"
W3M="$(command -v w3m 2>/dev/null || printf '/usr/bin/w3m')"
WC="$(command -v wc 2>/dev/null || printf '/usr/bin/wc')"
WGET="$(command -v wget 2>/dev/null || printf '/usr/bin/wget')"
WHEREIS="$(command -v whereis 2>/dev/null || printf '/usr/bin/whereis')"
XARGS="$(command -v xargs 2>/dev/null || printf '/usr/bin/xargs')"
YES="$(command -v yes 2>/dev/null || printf '/usr/bin/yes')"
CLAMSCAN="$(command -v clamscan 2>/dev/null || printf '/usr/bin/clamscan')"
FRESHCLAM="$(command -v freshclam 2>/dev/null || printf '/usr/bin/freshclam')"
