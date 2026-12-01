#!/bin/sh
toshy-config-stop
toshy-services-stop

sleep 3

sudo /usr/bin/systemctl hibernate
