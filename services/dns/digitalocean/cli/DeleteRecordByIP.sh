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

websiteurl="${4}"
domainurl="$(${ECHO} ${4} | ${CUT} -d'.' -f2-)"
subdomain="$(${ECHO} ${4} | ${AWK} -F'.' '{print $1}')"
ip="${5}"
dns="${6}"

record_id="$(/usr/local/bin/doctl compute domain records list ${domainurl} --config /root/.config/doctl/dns-do-config.yaml -o json | ${JQ} -r '.[] | select (.data == "'${ip}'").id')"
if [ "${record_id}" != "" ]
then
	/usr/local/bin/doctl compute domain records delete  ${domainurl} ${record_id} --config /root/.config/doctl/dns-do-config.yaml
fi
