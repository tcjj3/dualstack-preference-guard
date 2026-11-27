#!/usr/bin/env bash
#PATH=/bin:/sbin:/usr/bin:/usr/sbin:/usr/local/bin:/usr/local/sbin:~/bin
#export PATH




[ -f /etc/gai.conf ] && mv /etc/gai.conf /etc/gai.bak.conf
echo "" > /etc/gai.conf
echo "label       ::1/128        0" >> /etc/gai.conf
echo "label       ::/0           1" >> /etc/gai.conf
echo "label       2002::/16      2" >> /etc/gai.conf
echo "label       ::/96          3" >> /etc/gai.conf
echo "label       ::ffff:0:0/96  4" >> /etc/gai.conf
echo "precedence  ::1/128        50" >> /etc/gai.conf
echo "precedence  ::/0           40" >> /etc/gai.conf
echo "precedence  2002::/16      30" >> /etc/gai.conf
echo "precedence  ::/96          20" >> /etc/gai.conf
echo "precedence  ::ffff:0:0/96  100" >> /etc/gai.conf
echo "" >> /etc/gai.conf
echo "" >> /etc/gai.conf




