#!/bin/sh
#: Name:        DeleteRecordByIP.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (DeleteRecordByIP.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       DeleteRecordByIP.sh [options]
#:              DeleteRecordByIP.sh [-h|--help]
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

authkey="${3}"
subdomain="$(${ECHO} ${4} | ${AWK} -F'.' '{print $1}')"
domainurl="$(${ECHO} ${4} | ${CUT} -d'.' -f2-)"
ip="${5}"
dns="${6}"

domain_id="$(${EXO} dns list --config /root/.config/exoscale/dns-exoscale.toml -O json | ${JQ} -r '.[] | select (.name == "'${domainurl}'").id')"

if [ "${domain_id}" != "" ]
then
	record_id="$(${EXO} dns show ${domain_id} --config /root/.config/exoscale/dns-exoscale.toml -O json | ${JQ} -r '.[] | select (.content == "'${ip}'").id')"
	if [ "${record_id}" != "" ]
	then
		"${EXO}" dns remove A ${domain_id} ${record_id} --config /root/.config/exoscale/dns-exoscale.toml
	fi
fi
