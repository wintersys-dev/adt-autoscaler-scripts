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

vpc_id="$(/usr/local/bin/doctl vpcs list -o json | ${JQ} -r '.[] | select (.region == "'${REGION}'") | select (.name == ("'${VPC_NAME}'")).id')"
firewall_id="$(/usr/local/bin/doctl -o json compute firewall list | ${JQ} -r '.[] | select (.name == "adt-webserver-'${BUILD_IDENTIFIER}'" ).id')"

"${SED}" -i "s/XXXXWEBSERVER_HOSTNAMEXXXX/${server_name}/g" ${HOME}/runtime/cloud-init/webserver.yaml
cloud_config="$(${CAT} ${HOME}/runtime/cloud-init/webserver.yaml)"

image="--image ${OS_CHOICE}"

if [ "${BUILD_FROM_SNAPSHOT}" = "1" ] && [ "${SNAPSHOT_ID}" != "" ]
then
	image="--image ${SNAPSHOT_ID}"
fi

key_id="$(/usr/local/bin/doctl compute ssh-key list -o json | ${JQ} '.[] | select (.name == "AGILE_TOOLKIT_PUBLIC_KEY-'${BUILD_IDENTIFIER}'").id')"

webserver_id="$(/usr/local/bin/doctl compute droplet create "${server_name}" -o json --size "${server_size}" ${image} --region "${REGION}" --ssh-keys "${key_id}" --vpc-uuid "${vpc_id}" --user-data "${cloud_config}" | ${JQ} -r '.[].id')"

"${SLEEP}" 5

if [ "${ACTIVE_FIREWALL}" = "2" ] || [ "${ACTIVE_FIREWALL}" = "3" ]
then
	/usr/local/bin/doctl compute firewall add-droplets ${firewall_id} --droplet-ids ${webserver_id}
fi
