#!/bin/sh
#: Name:        ProcessScalingEventsFromCron.sh
#: Purpose:     Cron-triggered guard script that prevents overlapping runs and invokes autoscaling event processing.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ProcessScalingEventsFromCron.sh
#:              ProcessScalingEventsFromCron.sh [-h|--help]
#:              Parameters:
#:              None       Reads installation state via ListFromDatastore.sh.
#:              Environment:
#:              HOME       Root directory of the autoscaler deployment toolkit
#:              Dependencies:
#:              - ${HOME}/services/datastore/config/wrapper/ListFromDatastore.sh
#:              - ${HOME}/autoscaler/ProcessScalingEvents.sh
#:              - External binaries: echo, grep, cut, mkdir, rm
#:              Exit Codes:
#:              0          Scaling event cycle completed cleanly, or skipped (not installed / already running)
#:              1          Missing HOME environment, missing scaling script, or scaling execution failure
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
process_scaling_events_script="${HOME}/autoscaler/ProcessScalingEvents.sh"

set -e

# Verify that HOME is set in the cron execution environment
if [ -z "${HOME}" ] || [ ! -d "${HOME}" ]
then
	"${ECHO}" "Error: HOME environment variable is unset or invalid." >&2
	exit 1
fi

# Abort silently if the deployment has not completed initial installation
installed_flag="$("${list_from_datastore_script}" "config" "INSTALLED_SUCCESSFULLY")"
if [ -z "${installed_flag}" ]
then
	exit 0
fi

# Ensure runtime directory exists and acquire an atomic lockfile to prevent overlapping scaling runs
runtime_dir="${HOME}/runtime"
lockfile="${runtime_dir}/autoscalelock.file"

if [ ! -d "${runtime_dir}" ]
then
	"${MKDIR}" -p "${runtime_dir}"
fi

if ! (set -C; : > "${lockfile}") 2>/dev/null
then
	exit 0
fi

# Guarantee lockfile removal on normal exit or termination signals
cleanup()
{
	"${RM}" -f "${lockfile}"
}
trap cleanup EXIT INT TERM HUP QUIT

# Verify and execute the autoscaling event processor
scaling_script="${process_scaling_events_script}"
if [ ! -x "${scaling_script}" ]
then
	"${ECHO}" "Error: Autoscaling processor script missing or not executable at ${scaling_script}" >&2
	exit 1
fi

set +e
"${scaling_script}"
scaling_exit_code="$?"
set -e

if [ "${scaling_exit_code}" -ne 0 ]
then
	"${ECHO}" "Error: ProcessScalingEvents.sh failed with exit code ${scaling_exit_code}." >&2
	exit 1
fi

exit 0
