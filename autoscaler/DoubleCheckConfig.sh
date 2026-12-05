#!/bin/sh
#: Name:        DoubleCheckConfig.sh
#: Purpose:     This makes sure that the config file for our new application has
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       DoubleCheckConfig.sh [options]
#:              DoubleCheckConfig.sh [-h|--help]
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

check_config_value_script="${HOME}/utilities/config/CheckConfigValue.sh"

private_ip="${1}"

config_status="not ok"

if [ "$("${check_config_value_script}" APPLICATION:joomla)" = "1" ]
then
	if [ "$(${CURL} -s -I --max-time 60 --insecure https://${private_ip}:443/configuration.php | ${GREP} -E 'HTTP*404')" = "" ]
	then
		config_status="ok"
	fi
fi
if [ "$("${check_config_value_script}" APPLICATION:wordpress)" = "1" ]
then
	if [ "$(${CURL} -s -I --max-time 60 --insecure https://${private_ip}:443/wp-config.php | ${GREP} -E 'HTTP*404')" = "" ]
	then
		config_status="ok"
	fi
fi
if [ "$("${check_config_value_script}" APPLICATION:drupal)" = "1" ]
then
	if [ "$(${CURL} -s -I --max-time 60 --insecure https://${private_ip}:443/sites/default/settings.php | ${GREP} -E 'HTTP*404')" = "" ]
	then
		config_status="ok"
	fi
fi
if [ "$("${check_config_value_script}" APPLICATION:moodle)" = "1" ]
then
	if [ "$(${CURL} -s -I --max-time 60 --insecure https://${private_ip}:443/config.php | ${GREP} -E 'HTTP*404')" = "" ]
	then
		config_status="ok"
	fi
fi

"${ECHO}" "${config_status}"
