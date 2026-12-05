#!/bin/sh
#: Name:        InstallVultr.sh
#: Purpose:     This script will install the Vultr CLI toolkit
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallVultr.sh [options]
#:              InstallVultr.sh [-h|--help]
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
install_go_script="${BUILD_HOME}/installation/InstallGo.sh"
send_email_script="${HOME}/services/email/SendEmail.sh"
install_vultr_script="${HOME}/runtime/installedsoftware/InstallVultr.sh"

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

count="0"
while [ ! -f /usr/bin/vultr ] && [ "${count}" -lt "5" ]
do
	if [ "${BUILDOS}" = "ubuntu" ]
	then

		if [ "$(${GREP} "^CLOUDCLITOOL:*" ${HOME}/runtime/software.dat | ${GREP} CLOUDCLITOOL:vultr:binary)" != "" ]
		then
			vultr_cli_version="$(${CURL} -L https://api.github.com/repos/vultr/vultr-cli/releases/latest | ${JQ} -r '.name')"
			"${WGET}" -c https://github.com/vultr/vultr-cli/releases/download/${vultr_cli_version}/vultr-cli_${vultr_cli_version}_linux_amd64.tar.gz -O- | "${TAR}" -xz -C /usr/bin
			"${MV}" "${VULTR_CLI}" "${VULTR}"
			"${CHOWN}" root:root "${VULTR}"
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${HOME}/runtime/software.dat | ${GREP} CLOUDCLITOOL:vultr:source)" != "" ]
		then
			"${install_go_script}" ${buildos}
			"${GO}" install github.com/vultr/vultr-cli/v3@latest
			vultr_bin="$(${FIND} / -name "vultr-cli" -print | ${GREP} "bin/vultr-cli")"
			"${LN}" -s ${vultr_bin} "${VULTR}"
		fi
	fi

	if [ "${BUILDOS}" = "debian" ]
	then
		if [ "$(${GREP} "^CLOUDCLITOOL:*" ${HOME}/runtime/software.dat | ${GREP} CLOUDCLITOOL:vultr:binary)" != "" ]
		then
			vultr_cli_version="$(${CURL} -L https://api.github.com/repos/vultr/vultr-cli/releases/latest | ${JQ} -r '.name')"
			"${WGET}" -c https://github.com/vultr/vultr-cli/releases/download/${vultr_cli_version}/vultr-cli_${vultr_cli_version}_linux_amd64.tar.gz -O- | "${TAR}" -xz -C /usr/bin
			"${MV}" "${VULTR_CLI}" "${VULTR}"
			"${CHOWN}" root:root "${VULTR}"
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${HOME}/runtime/software.dat | ${GREP} CLOUDCLITOOL:vultr:source)" != "" ]
		then
			"${install_go_script}" ${buildos}
			"${GO}" install github.com/vultr/vultr-cli/v3@latest
			vultr_bin="$(${FIND} / -name "vultr-cli" -print | ${GREP} "bin/vultr-cli")"
			"${LN}" -s ${vultr_bin} "${VULTR}"
		fi
	fi
	count="$((count + 1))"
done

if [ ! -x /usr/bin/vultr ] && [ "${count}" = "5" ]
then
	"${send_email_script}" "INSTALLATION ERROR VULTR" "I believe that vultr hasn't installed correctly, please investigate" "ERROR"
else
	"${TOUCH}" "${install_vultr_script}"
fi
