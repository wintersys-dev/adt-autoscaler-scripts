#!/bin/sh
#: Name:        InstallLinodeCLI.sh
#: Purpose:     This script will install the linode cli
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallLinodeCLI.sh [options]
#:              InstallLinodeCLI.sh [-h|--help]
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
run_service_command_script="${HOME}/utilities/processing/RunServiceCommand.sh"
send_email_script="${HOME}/services/email/SendEmail.sh"
install_linode_cli_script="${HOME}/runtime/installedsoftware/InstallLinodeCLI.sh"

USER_HOME="$(${AWK} -F: '{ print $1}' /etc/passwd | "${GREP}" "X*X")"
export HOME="/home/${USER_HOME}" | "${TEE}" -a ~/.bashrc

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
while [ ! -f /usr/local/bin/linode-cli ] && [ "${count}" -lt "5" ]
do
	if [ "${BUILDOS}" = "ubuntu" ]
	then
		if [ "$(${GREP} "^CLOUDCLITOOL:*" ${HOME}/runtime/software.dat | ${GREP} CLOUDCLITOOL:linode-cli:snap)" != "" ]
		then
			eval ${install_command} snapd ${tail_options}
			"${run_service_command_script}" snapd restart
			snap="$(${WHEREIS} snap | ${AWK} -F':' '{print $NF}' | "${AWK}" '{print $1}')"
			${snap} install linode-cli
			"${LN}" -s /snap/bin/linode-cli /usr/local/bin/linode-cli
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${HOME}/runtime/software.dat | ${GREP} CLOUDCLITOOL:linode-cli:pipx)" != "" ]
		then
			eval ${install_command} pipx ${tail_options}
			if [ -f /usr/local/bin/linode-cli ]
			then
				"${PIPX}" upgrade linode-cli
			else
				"${PIPX}" install linode-cli
				"${PIPX}" ensurepath
				# /usr/bin/ln -s /root/.local/bin/linode-cli /usr/local/bin/linode-cli
				"${LN}" -s ${HOME}/.local/share/pipx/venvs/linode-cli/bin/linode-cli /usr/local/bin/linode-cli
			fi
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:linode-cli:pip)" != "" ]
		then
			if [ ! -d ${HOME}/runtime/linode-env ]
			then
				"${MKDIR}" -p ${HOME}/runtime/linode-env
			fi

			${install_command} python3 python3-venv python3-pip ${tail_options}
			python3 -m venv ${HOME}/runtime/linode-env
			. ${HOME}/runtime/linode-env/bin/activate

			pip install --upgrade pip
			pip install linode-cli
			pip install boto3

			"${ECHO}" "HOME=$(cat /home/homedir.dat)" >  /usr/local/bin/linode-cli
			"${ECHO}" ". ${HOME}/runtime/linode-env/bin/activate" >> /usr/local/bin/linode-cli
			"${ECHO}" 'exec  ${HOME}/runtime/linode-env/bin/linode-cli "$@"' >> /usr/local/bin/linode-cli
			"${CHOWN}" root:root /usr/local/bin/linode-cli
			"${CHMOD}" 750 /usr/local/bin/linode-cli
		fi
	fi

	if [ "${BUILDOS}" = "debian" ]
	then
		if [ "$(${GREP} "^CLOUDCLITOOL:*" ${HOME}/runtime/software.dat | ${GREP} CLOUDCLITOOL:linode-cli:snap)" != "" ]
		then
			eval ${install_command} snapd ${tail_options}
			"${run_service_command_script}" snapd restart
			snap="$(${WHEREIS} snap | ${AWK} -F':' '{print $NF}' | "${AWK}" '{print $1}')"
			${snap} install linode-cli
			"${LN}" -s /snap/bin/linode-cli /usr/local/bin/linode-cli
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${HOME}/runtime/software.dat | ${GREP} CLOUDCLITOOL:linode-cli:pip)" != "" ]
		then
			eval ${install_command} pipx ${tail_options}
			if [ -f /usr/local/bin/linode-cli ]
			then
				"${PIPX}" upgrade linode-cli
			else
				"${PIPX}" install linode-cli
				"${PIPX}" ensurepath
				# /usr/bin/ln -s /root/.local/bin/linode-cli /usr/local/bin/linode-cli
				"${LN}" -s ${HOME}/.local/share/pipx/venvs/linode-cli/bin/linode-cli /usr/local/bin/linode-cli
			fi
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:linode-cli:pip)" != "" ]
		then
			if [ ! -d ${HOME}/runtime/linode-env ]
			then
				"${MKDIR}" -p ${HOME}/runtime/linode-env
			fi

			${install_command} python3 python3-venv python3-pip ${tail_options}
			python3 -m venv ${HOME}/runtime/linode-env
			. ${HOME}/runtime/linode-env/bin/activate

			pip install --upgrade pip
			pip install linode-cli
			pip install boto3

			"${ECHO}" "HOME=$(cat /home/homedir.dat)" >  /usr/local/bin/linode-cli
			"${ECHO}" ". ${HOME}/runtime/linode-env/bin/activate" >> /usr/local/bin/linode-cli
			"${ECHO}" 'exec  ${HOME}/runtime/linode-env/bin/linode-cli "$@"' >> /usr/local/bin/linode-cli
			"${CHOWN}" root:root /usr/local/bin/linode-cli
			"${CHMOD}" 750 /usr/local/bin/linode-cli
		fi
		count="$((count + 1))"
	fi
done

if [ ! -x /usr/local/bin/linode-cli ] && [ "${count}" = "5" ]
then
	"${send_email_script}" "INSTALLATION ERROR LINODE-CLI" "I believe that linode cli hasn't installed correctly, please investigate" "ERROR"
else
	"${TOUCH}" "${install_linode_cli_script}"
fi
