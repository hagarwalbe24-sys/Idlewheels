#!/bin/bash
# IdleWheels first-boot setup (Ubuntu 24.04). Log: /var/log/idlewheels-setup.log
umask 077
exec > /var/log/idlewheels-setup.log 2>&1
set -euo pipefail
export HOME=/root DEBIAN_FRONTEND=noninteractive
fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
echo '/swapfile none swap sw 0 0' >> /etc/fstab
apt-get update -y
apt-get install -y openjdk-17-jdk-headless mysql-server git openssl
systemctl enable --now mysql
git clone --depth 1 https://github.com/hagarwalbe24-sys/Idlewheels.git /opt/idlewheels
cd /opt/idlewheels
mysql < src/main/resources/db/schema.sql
P="$(openssl rand -hex 24)"
mysql -e "CREATE USER IF NOT EXISTS 'idlewheels_app'@'localhost' IDENTIFIED BY '$P'; ALTER USER 'idlewheels_app'@'localhost' IDENTIFIED BY '$P'; GRANT SELECT, INSERT, UPDATE, DELETE ON idlewheels.* TO 'idlewheels_app'@'localhost'; FLUSH PRIVILEGES;"
printf 'SPRING_PROFILES_ACTIVE=prod\nSERVER_PORT=80\nDB_URL=jdbc:mysql://localhost:3306/idlewheels\nDB_USERNAME=idlewheels_app\nDB_PASSWORD=%s\n' "$P" > /etc/idlewheels.env
chmod 600 /etc/idlewheels.env
unset P
echo "database ready"
sh ./mvnw -B -q -DskipTests package
cp target/IdleWheels-0.0.1-SNAPSHOT.jar /opt/idlewheels/idlewheels.jar
mkdir -p /home/ubuntu/uploads
chown -R ubuntu:ubuntu /home/ubuntu/uploads /opt/idlewheels
echo "build ready"
cat > /etc/systemd/system/idlewheels.service <<'UNIT'
[Unit]
Description=IdleWheels Spring Boot app
After=network.target mysql.service
Requires=mysql.service
 
[Service]
User=ubuntu
WorkingDirectory=/opt/idlewheels
EnvironmentFile=/etc/idlewheels.env
ExecStart=/usr/bin/java -Xms256m -Xmx768m -jar /opt/idlewheels/idlewheels.jar
AmbientCapabilities=CAP_NET_BIND_SERVICE
Restart=always
RestartSec=5
 
[Install]
WantedBy=multi-user.target
UNIT
chmod 644 /etc/systemd/system/idlewheels.service
systemctl daemon-reload
systemctl enable --now idlewheels
echo "IDLEWHEELS SETUP DONE"
