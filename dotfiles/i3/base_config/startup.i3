{#
# vim: se filetype=i3 :
#}

{% if ansible_hostname not in ("sam_laptop", "sm-fswbsk088") %}
# Run the lxpolkit daemon
exec --no-startup-id mate-polkit & disown
{% endif %}

# # I also want to get a browser, terminal and music to start on login
exec firefox-devedition & disown
exec spotify & disown
exec alacritty & disown

{% if ansible_hostname not in ("sam_laptop", "sm-fswbsk088") %}
exec --no-startup-id flameshot --min_at_startup & disown
{% endif %}

# Enable numlock by default
exec --no-startup-id numlockx on

# Lock on timeout after 5 minutes. lock.sh is deployed by home-manager to
# ~/.config/i3/scripts/lock.sh (see linux_base), so this works on every host.
exec --no-startup-id xautolock -time 5 -locker ~/.config/i3/scripts/lock.sh

# Set the desktop background. ~/.background-image is home-manager managed
# (linux_base sets a default image; machine configs mkForce their own), so
# this works on every host -- unlike the old ~/Pictures/desktop.jpg path,
# which doesn't exist here and made feh bail out ("does not exist - skipping").
exec --no-startup-id feh --bg-scale ~/.background-image

{% if ansible_hostname in ("sm-fswbsk088") %}
# TODO - Run a script to detect if I'm docked or not and choose layout accordingly.
# Set Keyboard layout to US
exec --no-startup-id setxkbmap -layout us -option ctrl:nocaps
{% else %}
# Set Keyboard layout to GB by nixOS, no action needed here.
{% endif %}

{% if ansible_hostname in ("sm-fswbsk088") %}
# Auto-mount disks
exec --no-startup-id udiskie --tray & disown
{% endif %}

{% if ansible_hostname == "sm-fswbsk013" %}
# Ensure that my primary network connection is brought up
exec --no-startup-id nmcli connection up Ethernet
{% elif ansible_hostname == "sam-elem-desktop" %}
# Ensure that my primary network connection is brought up
exec --no-startup-id nmcli connection up no2hp
{% endif %}

