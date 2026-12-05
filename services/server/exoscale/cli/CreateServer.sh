#!/bin/sh
#: Name:        CreateServer.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (CreateServer.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       CreateServer.sh [options]
#:              CreateServer.sh [-h|--help]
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
get_operating_system_version_script="${HOME}/services/server/GetOperatingSystemVersion.sh"

export HOME="$(cat /home/homedir.dat)"

server_size="${1}"
server_name="${2}"

CLOUDHOST="$("${extract_config_value_script}" 'CLOUDHOST')"
BUILD_IDENTIFIER="$("${extract_config_value_script}" 'BUILDIDENTIFIER')"
BUILDOS="$("${extract_config_value_script}" 'BUILDOS')"
BUILDOS_VERSION="$("${extract_config_value_script}" 'BUILDOSVERSION')"
REGION="$("${extract_config_value_script}" 'REGION')"
DDOS_PROTECTION="$("${extract_config_value_script}" 'ENABLEDDOSPROTECTION')"
VPC_IP_RANGE="$("${extract_config_value_script}" 'VPCIPRANGE')"
VPC_NAME="$("${extract_config_value_script}" 'VPCNAME')"
BUILD_IDENTIFIER="$("${extract_config_value_script}" 'BUILDIDENTIFIER')"
ACTIVE_FIREWALL="$("${extract_config_value_script}" 'ACTIVEFIREWALLS')"
BUILD_FROM_SNAPSHOT="$("${extract_config_value_script}" 'BUILDFROMSNAPSHOT')"
OS_CHOICE="$("${get_operating_system_version_script}")"

SNAPSHOT_ID=""
if [ "${BUILD_FROM_SNAPSHOT}" = "1" ]
then
	SNAPSHOT_ID="$("${extract_config_value_script}" 'SNAPSHOTID')"
fi

template_visibility=" --template-visibility public "

"${SED}" -i "s/XXXXWEBSERVER_HOSTNAMEXXXX/${server_name}/g" ${HOME}/runtime/cloud-init/webserver.yaml
cloud_config="${HOME}/runtime/cloud-init/webserver.yaml"

if [ "${BUILD_FROM_SNAPSHOT}" = "1" ] && [ "${SNAPSHOT_ID}" != "" ]
then
	OS_CHOICE="${SNAPSHOT_ID}"
	template_visibility="--template-visibility private"
fi

user_data="--cloud-init ${cloud_config}"

firewall=""

if [ "${ACTIVE_FIREWALL}" = "2" ] || [ "${ACTIVE_FIREWALL}" = "3" ]
then
	firewall="--security-group adt-webserver-${BUILD_IDENTIFIER} "
fi

"${EXO}" compute instance create "${server_name}" --instance-type standard.${server_size}  ${firewall} --template "${OS_CHOICE}" ${template_visibility} --zone ${REGION} ${user_data}

if [ "$(${EXO} compute private-network list -O json | ${JQ} -r '.[] | select (.name == "adt_private_net_'${REGION}'").id')" = "" ]
then
	"${EXO}" compute private-network create adt_private_net_${REGION} --zone ${REGION} --start-ip 10.0.0.20 --end-ip 10.0.0.200 --netmask 255.255.255.0
fi
"${EXO}" compute instance private-network attach  ${server_name} adt_private_net_${REGION} --zone ${REGION}
