#!/bin/sh

toshy-config-stop
toshy-services-stop

sleep 3

swaymsg exit

