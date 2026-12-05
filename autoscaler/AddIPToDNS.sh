#!/bin/sh
#: Name:        AddIPToDNS.sh
#: Purpose:     This script will take an ip address as a parameter and using the AddRecord.sh script
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       AddIPToDNS.sh [options]
#:              AddIPToDNS.sh [-h|--help]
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
extract_config_values_script="${HOME}/utilities/config/ExtractConfigValues.sh"
list_from_datastore_script="${HOME}/services/datastore/config/wrapper/ListFromDatastore.sh"
get_server_private_ip_address_by_public_ip_address_script="${HOME}/services/server/GetServerPrivateIPAddressByPublicIPAddress.sh"
get_record_id_script="${HOME}/services/dns/GetRecordID.sh"
delete_record_by_ip_script="${HOME}/services/dns/DeleteRecordByIP.sh"
add_record_script="${HOME}/services/dns/AddRecord.sh"

if [ ! -d ${HOME}/logs/add_ip_to_dns ]
then
	"${MKDIR}" -p ${HOME}/logs/add_ip_to_dns
fi

log_file="ip_out_$(${DATE} | ${SED} 's/ //g')"
err_file="ip_err_$(${DATE} | ${SED} 's/ //g')"

exec 1>>${HOME}/logs/add_ip_to_dns/${log_file}
exec 2>>${HOME}/logs/add_ip_to_dns/${err_file}

WEBSITE_URL="$("${extract_config_value_script}" 'WEBSITEURL')"
DNS_CHOICE="$("${extract_config_value_script}" 'DNSCHOICE')"
DNS_SECURITY_KEY="$("${extract_config_values_script}" 'DNSSECURITYKEY' stripped | "${SED}" 's/ /:/g')"
DNS_USERNAME="$("${extract_config_value_script}" 'DNSUSERNAME')"
CLOUDHOST="$("${extract_config_value_script}" 'CLOUDHOST')"

if [ "$("${list_from_datastore_script}" "config" "INSTALLED_SUCCESSFULLY")" = "" ]
then
	exit
fi

#Get the ip address which has been passed as a parameter and check it
ip="${1}"
ipcheck="$("${get_server_private_ip_address_by_public_ip_address_script}" ${ip})"

#If the ip address checks out we can begin the process of adding it
if [ "${ipcheck}" != "" ]
then
	#Add the ip address to the DNS provider. Once this is done, the webserver should be online then.
	#zonename="$(/bin/echo ${WEBSITE_URL} | /usr/bin/awk -F'.' '{$1=""}1' | /bin/sed 's/^ //g' | /bin/sed 's/ /./g')"
	#zoneid="$(${HOME}/services/dns/GetZoneID.sh "${zonename}" "${DNS_USERNAME}" "${DNS_SECURITY_KEY}" "${DNS_CHOICE}")"
	if [ "$("${get_record_id_script}" "${WEBSITE_URL}" "${ip}")" != "" ]
	then
		"${delete_record_by_ip_script}" "${WEBSITE_URL}" "${ip}"
	fi
	"${add_record_script}" "${WEBSITE_URL}" "${ip}"
fi
