#!/bin/sh
#: Name:        AdjustDBaaSFirewall.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (AdjustDBaaSFirewall.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       AdjustDBaaSFirewall.sh [options]
#:              AdjustDBaaSFirewall.sh [-h|--help]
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
list_from_datastore_script="${HOME}/services/datastore/operations/ListFromDatastore.sh"
extract_config_values_script="${HOME}/utilities/config/ExtractConfigValues.sh"
get_server_public_ip_addresses_script="${HOME}/services/server/GetServerPublicIPAddresses.sh"

ip_to_delete="${1}"

BUILD_IDENTIFIER="$("${extract_config_value_script}" 'BUILDIDENTIFIER')"
REGION="$("${extract_config_value_script}" 'REGION')"
CLOUDHOST="$("${extract_config_value_script}" 'CLOUDHOST')"
MULTI_REGION="$("${extract_config_value_script}" 'MULTIREGION')"
PRIMARY_REGION="$("${extract_config_value_script}" 'PRIMARYREGION')"
WEBSITE_URL="$("${extract_config_value_script}" 'WEBSITEURL')"
VPC_IP_RANGE="$("${extract_config_value_script}" 'VPCIPRANGE')"

multi_region_ips=""

if [ ! -d ${HOME}/runtime/dbaas_allowed_ips ]
then
	"${MKDIR}" -p ${HOME}/runtime/dbaas_allowed_ips
fi

if [ "${MULTI_REGION}" = "1" ] && [ "${PRIMARY_REGION}" != "1" ]
then
	multi_region_bucket="$(${ECHO} ${WEBSITE_URL} | ${SED} 's/\./-/g')-multi-region"
	multi_region_ips="$("${list_from_datastore_script}" "multi-region" "dbaas_ips/*" | ${AWK} -F'/' '{print $NF}')"

	"${TOUCH}" ${HOME}/runtime/dbaas_allowed_ips/ip_list.dat

	modified="no"
	for ip in ${multi_region_ips}
	do
		if [ "$(${GREP} ${ip} ${HOME}/runtime/dbaas_allowed_ips/ip_list.dat)" = "" ]
		then
			"${ECHO}" "${ip}" >> ${HOME}/runtime/dbaas_allowed_ips/ip_list.dat
			modified="yes"
		fi
		for ip in $("${CAT}" ${HOME}/runtime/dbaas_allowed_ips/ip_list.dat)
		do
			if [ "$(${ECHO} ${multi_region_ips} | ${GREP} ${ip})" = "" ]
			then
				"${SED}" -i "#${ip}#d"  ${HOME}/runtime/dbaas_allowed_ips/ip_list.dat
				modified="yes"
			fi
		done
	done

	if [ "${modified}" = "no" ]
	then
		exit
	fi
fi

dbaas="$("${extract_config_values_script}" "DATABASEDBaaSINSTALLATIONTYPE" "stripped")"
cluster_name="$(${ECHO} ${dbaas} | ${AWK} '{print $8}')"
cluster_id="$(/usr/local/bin/doctl database list -o json | ${JQ} -r '.[] | select (.name == "'${cluster_name}'").id')"

webserver_ips="$("${get_server_public_ip_addresses_script}" "ws-${REGION}-${BUILD_IDENTIFIER}")"
database_ips="$("${get_server_public_ip_addresses_script}" "db-${REGION}-${BUILD_IDENTIFIER}")"

ipaddresses="${webserver_ips} ${database_ips}"

if [ "${multi_region_ips}" != "" ]
then
	for ip in ${multi_region_ips}
	do
		ipaddresses="${ipaddresses} ${ip}"
	done
fi

ipaddresses="${ipaddresses} ${VPC_IP_RANGE}"

if [ "${cluster_id}" != "" ]
then
	if [ "${ip_to_delete}" != "" ]
	then
		uuid="$(/usr/local/bin/doctl databases firewalls list ${cluster_id} -o json | ${JQ} -r '.[] | select (.value == "'${ip_to_delete}'").uuid')"
		if [ "${uuid}" != "" ]
		then
			/usr/local/bin/doctl databases firewalls remove ${cluster_id} --uuid ${uuid}
		fi
	elif [ "${ipaddresses}" != "" ]
	then
		for ip in ${ipaddresses}
		do
			if [ "$(/usr/local/bin/doctl databases firewalls list ${cluster_id} | ${GREP} -w "${ip}")" = "" ]
			then
				/usr/local/bin/doctl databases firewalls append ${cluster_id} --rule ip_addr:${ip}
			fi
		done
	fi
fi

"${ECHO}" "${ipaddresses}" > ${HOME}/runtime/dbaas_allowed_ips/ip_list.dat
