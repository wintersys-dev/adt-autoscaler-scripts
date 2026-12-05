#!/bin/sh
#: Name:        AddRecord.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (AddRecord.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       AddRecord.sh [options]
#:              AddRecord.sh [-h|--help]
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

send_email_script="${HOME}/services/email/SendEmail.sh"

authkey="${3}"
subdomain="$(${ECHO} ${4} | ${AWK} -F'.' '{print $1}')"
domainurl="$(${ECHO} ${4} | ${CUT} -d'.' -f2-)"
ip="${5}"
dns="${6}"

count="0"
id="$(${EXO} dns list --config /root/.config/exoscale/dns-exoscale.toml -O json | ${JQ} -r '.[] | select (.name == "'${domainurl}'").id')"

if [ "${id}" != "" ]
then
	while [ "${count}" -lt "5" ] && [ "$(${EXO} dns show ${id} --config /root/.config/exoscale/dns-exoscale.toml -O json | ${JQ} -r '.[] | select (.content == "'${ip}'").id')" = "" ]
	do
		count="$((count + 1))"
		"${EXO}" dns add A ${domainurl} -a ${ip} -n ${subdomain} -t 60 --config /root/.config/exoscale/dns-exoscale.toml
	done
fi

if [ "${count}" = "5" ] || [ "${id}" = "" ]
then
	"${send_email_script}" "FAILED TO ADD IP ADDRESS TO DNS SYSTEM" "IP address (${ip}) for domain ${domainurl}) could not be added to the DNS system" "ERROR"
fi
