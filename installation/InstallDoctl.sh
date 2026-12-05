#!/bin/sh
#: Name:        InstallDoctl.sh
#: Purpose:     This script will install tugboat
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallDoctl.sh [options]
#:              InstallDoctl.sh [-h|--help]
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
set -e
if [ -r /home/homedir.dat ]
then
	HOME="$(cat /home/homedir.dat)"
	[ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi

fi

extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"
extract_build_style_values_script="${HOME}/utilities/config/ExtractBuildStyleValues.sh"
nala_wrapper_script="${HOME}/installation/nala_wrapper.sh"
aptitude_wrapper_script="${HOME}/installation/aptitude_wrapper.sh"
send_email_script="${HOME}/services/email/SendEmail.sh"
install_doctl_script="${HOME}/runtime/installedsoftware/InstallDoctl.sh"

if [ "${1}" != "" ]
then
	buildos="${1}"
fi

if [ "${buildos}" = "" ]
then
	BUILDOS="$("${extract_config_value_script}" 'BUILDOS')"
else
	BUILDOS="${buildos}"
fi

manager=""
options=""
tail_options=""
if [ "$("${extract_build_style_values_script}" "PACKAGEMANAGER" | ${AWK} -F':' '{print $NF}')" = "apt" ]
then
	manager="${APT}"
	options="-o DPkg::Lock::Timeout=-1 -o Dpkg::Use-Pty=0 -qq -y"
elif [ "$("${extract_build_style_values_script}" "PACKAGEMANAGER" | ${AWK} -F':' '{print $NF}')" = "apt-get" ]
then
	manager="${APT_GET}"
	options="-o DPkg::Lock::Timeout=-1 -o Dpkg::Use-Pty=0 -qq -y"
elif [ "$("${extract_build_style_values_script}" "PACKAGEMANAGER" | ${AWK} -F':' '{print $NF}')" = "nala" ]
then
	manager="${nala_wrapper_script}"
	tail_options="-y"
elif [ "$("${extract_build_style_values_script}" "PACKAGEMANAGER" | ${AWK} -F':' '{print $NF}')" = "aptitude" ]
then
	manager="${aptitude_wrapper_script}"
	options="-y -o Dpkg::Options::='--force-confdef' -o Dpkg::Options::='--force-confold'"
fi

export DEBIAN_FRONTEND=noninteractive
install_command="${manager} ${options} install "

count="0"
while [ ! -f /usr/local/bin/doctl ] && [ "${count}" -lt "5" ]
do
	if [ "${BUILDOS}" = "ubuntu" ]
	then
		if [ "$(${GREP} "^CLOUDCLITOOL:*" ${HOME}/runtime/software.dat | ${GREP} CLOUDCLITOOL:doctl:snap)" != "" ]
		then
			eval ${install_command} snapd ${tail_options}
			snap="$(${WHEREIS} snap | ${AWK} -F':' '{print $NF}' | "${AWK}" '{print $1}')"
			${snap} install doctl
			"${LN}" -s /snap/bin/doctl /usr/local/bin/doctl
			"${MKDIR}" -p /root/.config/doctl
			"${CP}" ${HOME}/.config/doctl/config.yaml /root/.config/doctl
			"${CHMOD}" 400 ${HOME}/.config/doctl/config.yaml /root/.config/doctl/config.yaml
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${HOME}/runtime/software.dat | ${GREP} CLOUDCLITOOL:doctl:binary)" != "" ]
		then
			"${CURL}" -sL $("${CURL}" -s https://api.github.com/repos/digitalocean/doctl/releases/latest | "${GREP}" "http.*linux-amd64.tar.gz" | "${AWK}" '{print $2}' | "${SED}" 's|[\"\,]*||g') | "${TAR}" xzvf - -C /usr/local/bin
		fi
	fi

	if [ "${BUILDOS}" = "debian" ]
	then
		if [ "$(${GREP} "^CLOUDCLITOOL:*" ${HOME}/runtime/software.dat | ${GREP} CLOUDCLITOOL:doctl:snap)" != "" ]
		then
			eval ${install_command} snapd ${tail_options}
			snap="$(${WHEREIS} snap | ${AWK} -F':' '{print $NF}' | "${AWK}" '{print $1}')"
			${snap} install doctl
			"${LN}" -s /snap/bin/doctl /usr/local/bin/doctl
			"${MKDIR}" -p /root/.config/doctl
			"${CP}" ${HOME}/.config/doctl/config.yaml /root/.config/doctl
			"${CHMOD}" 400 ${HOME}/.config/doctl/config.yaml /root/.config/doctl/config.yaml
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${HOME}/runtime/software.dat | ${GREP} CLOUDCLITOOL:doctl:binary)" != "" ]
		then
			"${CURL}" -sL $("${CURL}" -s https://api.github.com/repos/digitalocean/doctl/releases/latest | "${GREP}" "http.*linux-amd64.tar.gz" | "${AWK}" '{print $2}' | "${SED}" 's|[\"\,]*||g') | "${TAR}" xzvf - -C /usr/local/bin
		fi
	fi
	count="$((count + 1))"
done

if [ ! -x /usr/local/bin/doctl ] && [ "${count}" = "5" ]
then
	"${send_email_script}" "INSTALLATION ERROR DOCTL" "I believe that doctl hasn't installed correctly, please investigate" "ERROR"
else
	"${TOUCH}" "${install_doctl_script}"
fi
