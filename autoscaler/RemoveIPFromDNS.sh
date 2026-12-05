#!/bin/sh
#: Name:        RemoveIPFromDNS.sh
#: Purpose:     This script will remove the IP address passed as a parameter from
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       RemoveIPFromDNS.sh [options]
#:              RemoveIPFromDNS.sh [-h|--help]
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

list_from_datastore_script="${HOME}/services/datastore/config/wrapper/ListFromDatastore.sh"
extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"
extract_config_values_script="${HOME}/utilities/config/ExtractConfigValues.sh"
get_record_id_script="${HOME}/services/dns/GetRecordID.sh"
delete_record_script="${HOME}/services/dns/DeleteRecord.sh"

if [ ! -d ${HOME}/logs/remove_ip_from_dns ]
then
	"${MKDIR}" -p ${HOME}/logs/remove_ip_from_dns
fi

log_file="removed_ip_out"
err_file="removed_ip_err"

exec 1>>${HOME}/logs/remove_ip_from_dns/${log_file}
exec 2>>${HOME}/logs/remove_ip_from_dns/${err_file}

#If the toolkit hasn't fully installed, we don't do anything

if [ "$("${list_from_datastore_script}" "config" "INSTALLED_SUCCESSFULLY")" = "" ]
then
	exit
fi

WEBSITE_URL="$("${extract_config_value_script}" 'WEBSITEURL')"
DNS_CHOICE="$("${extract_config_value_script}" 'DNSCHOICE')"
DNS_SECURITY_KEY="$("${extract_config_values_script}" 'DNSSECURITYKEY' stripped | "${SED}" 's/ /:/g')"
DNS_USERNAME="$("${extract_config_value_script}" 'DNSUSERNAME')"
CLOUDHOST="$("${extract_config_value_script}" 'CLOUDHOST')"

ip="${1}"

#remove the ip address which has been passed as a parameter from the DNS provider
#zonename="$(/bin/echo ${WEBSITE_URL} | /usr/bin/awk -F'.' '{$1=""}1' | /bin/sed 's/^ //g' | /bin/sed 's/ /./g')"
#zoneid="$(${HOME}/services/dns/GetZoneID.sh "${zonename}" "${DNS_USERNAME}" "${DNS_SECURITY_KEY}" "${DNS_CHOICE}")"
recordid="$("${get_record_id_script}" "${WEBSITE_URL}" "${ip}")"

if [ "${recordid}" != "" ]
then
	"${delete_record_script}" "${recordid}" "${WEBSITE_URL}"
fi
