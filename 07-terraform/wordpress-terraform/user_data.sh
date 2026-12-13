#!/bin/bash

set -euxo pipefail
# -e: stop on the first error   -u: error on undefined variables
# -x: print each command to the log (great for debugging)
# -o pipefail: a failure anywhere in a pipe counts as failure

# --- Settings (these become Terraform variables later) ---
DB_NAME="wordpress"
DB_USER="wpuser"
DB_PASS="WpPass2026Change"   # placeholder - secrets handling comes later in the course

# --- Install the LAMP stack ---
apt-get update -y
# DEBIAN_FRONTEND=noninteractive stops installers pausing to ask questions
DEBIAN_FRONTEND=noninteractive apt-get install -y \
  apache2 mariadb-server php libapache2-mod-php php-mysql \
  php-curl php-gd php-mbstring php-xml php-zip wget

# Start the services now AND on every future boot
systemctl enable --now apache2 mariadb

# --- Create the database and a dedicated user for WordPress ---
mysql -e "CREATE DATABASE IF NOT EXISTS ${DB_NAME};"
mysql -e "CREATE USER IF NOT EXISTS '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';"
mysql -e "GRANT ALL PRIVILEGES ON ${DB_NAME}.* TO '${DB_USER}'@'localhost';"
mysql -e "FLUSH PRIVILEGES;"

# --- Download WordPress and put it where Apache serves files from ---
cd /tmp
wget -q https://wordpress.org/latest.tar.gz
tar -xzf latest.tar.gz
rm -rf /var/www/html/*          # remove Apache's default index.html (see "What breaks")
cp -r wordpress/* /var/www/html/

# --- Point WordPress at the database ---
cp /var/www/html/wp-config-sample.php /var/www/html/wp-config.php
sed -i "s/database_name_here/${DB_NAME}/" /var/www/html/wp-config.php
sed -i "s/username_here/${DB_USER}/"      /var/www/html/wp-config.php
sed -i "s/password_here/${DB_PASS}/"      /var/www/html/wp-config.php

# Apache runs as the user "www-data", so it must own the files
chown -R www-data:www-data /var/www/html
systemctl restart apache2