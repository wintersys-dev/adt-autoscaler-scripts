#!/bin/sh
#: Name:        InstallCloudhostTools.sh
#: Purpose:     This script will install the tools for the selected cloudhost.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallCloudhostTools.sh [options]
#:              InstallCloudhostTools.sh [-h|--help]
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

extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"
install_doctl_script="${HOME}/installation/InstallDoctl.sh"
install_exo_script="${HOME}/installation/InstallExo.sh"
extract_build_style_values_script="${HOME}/utilities/config/ExtractBuildStyleValues.sh"
install_linode_cli_script="${HOME}/installation/InstallLinodeCLI.sh"
install_go_script="${HOME}/installation/InstallGo.sh"
install_vultr_script="${HOME}/installation/InstallVultr.sh"

HOME="$(cat /home/homedir.dat)"
[ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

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

CLOUDHOST="$("${extract_config_value_script}" 'CLOUDHOST')"

if [ "${CLOUDHOST}" = "digitalocean" ]
then
	"${ECHO}" "${0} $(${DATE}): Building for the Digital Ocean provider"
	"${install_doctl_script}" ${BUILDOS}
	"${CHMOD}" 400 {HOME}/.config/doctl/config.yaml
	"${TOUCH}" ${HOME}/DROPLET
fi

if [ "${CLOUDHOST}" = "exoscale" ]
then
	"${ECHO}" "${0} $(${DATE}): Building for the Exoscale provider"
	"${install_exo_script}" ${BUILDOS}
	"${CHMOD}" 400 ${HOME}/.config/exoscale/exoscale.toml
	"${TOUCH}" ${HOME}/EXOSCALE
fi

if [ "${CLOUDHOST}" = "linode" ] && [ "$("${extract_build_style_values_script}" "ORCHESTRATION_TOOL" | ${AWK} -F':' '{print $NF}')" = "cli" ]
then
	"${ECHO}" "${0} $(${DATE}): Building for the Linode provider"
	"${install_linode_cli_script}" ${BUILDOS}
	"${CHMOD}" 400 ${HOME}/.config/linode-cli
	"${TOUCH}" ${HOME}/LINODE
fi

if [ "${CLOUDHOST}" = "vultr" ]
then
	"${ECHO}" "${0} $(${DATE}): Building for the Vultr provider"
	"${install_go_script}" ${BUILDOS}
	"${install_vultr_script}" ${BUILDOS}
	"${TOUCH}" ${HOME}/VULTR
fi
