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

export VULTR_API_KEY="$(${LS} ${HOME}/.config/VULTRAPIKEY:* | ${AWK} -F':' '{print $NF}')"
OS_CHOICE="$(${VULTR} os list -o json | ${JQ} -r --arg os_choice "${OS_CHOICE}" '.os[] | select (.name | contains ($os_choice)).id')"

#  if ( [ "$(/usr/bin/vultr vpc2 list -o json | /usr/bin/jq -r '.vpcs[] | select (.description == "adt-vpc").id')" = "" ] )
if [ "$(${VULTR} vpc list -o json | ${JQ} -r '.vpcs[] | select (.description == "'${VPC_NAME}'").id')" = "" ]
then
	# /usr/bin/vultr vpc2 create --region="${REGION}" --description="${VPC_NAME}" --ip-type="v4" --ip-block="192.168.0.0" --prefix-length="16"
	subnet="$(${ECHO} ${VPC_IP_RANGE} | ${AWK} -F'/' '{print $1}')"
	size="$(${ECHO} ${VPC_IP_RANGE} | ${AWK} -F'/' '{print $2}')"
	"${VULTR}" vpc create --region="${REGION}" --description="${VPC_NAME}" --subnet="${subnet}" --size="${size}"
fi

#vpc_id="$(/usr/bin/vultr vpc2 list -o json | /usr/bin/jq -r '.vpcs[] | select (.description == "adt-vpc").id')"
vpc_id="$(${VULTR} vpc list -o json | ${JQ} -r '.vpcs[] | select (.description == "'${VPC_NAME}'").id')"

firewall_id="$(${VULTR} firewall group list -o json | ${JQ} -r '.firewall_groups[] | select (.description == "adt-webserver-'${BUILD_IDENTIFIER}'").id')"

snapshot=""
os="--os=${OS_CHOICE}"

if [ "${BUILD_FROM_SNAPSHOT}" = "1" ] && [ "${SNAPSHOT_ID}" != "" ]
then
	snapshot="--snapshot=${SNAPSHOT_ID}"
	os=""
fi

cloud_config="${HOME}/runtime/cloud-init/webserver.yaml"

ddos=""
if [ "${DDOS_PROTECTION}" = "1" ]
then
	ddos="--ddos=true"
fi

firewall=""
if [ "${ACTIVE_FIREWALL}" = "2" ] || [ "${ACTIVE_FIREWALL}" = "3" ]
then
	firewall="--firewall-group=${firewall_id}"
fi

"${SED}" -i "s/XXXXWEBSERVER_HOSTNAMEXXXX/${server_name}/g" ${HOME}/runtime/cloud-init/webserver.yaml

"${VULTR}" instance create --label="${server_name}" --region="${REGION}" --plan="${server_size}" --ipv6=false ${snapshot} ${os} ${ddos} ${firewall} --userdata="$(${CAT} ${cloud_config})" --vpc-enable --vpc-ids ${vpc_id}
