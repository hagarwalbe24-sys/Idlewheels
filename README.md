# IdleWheels

IdleWheels is a Spring Boot vehicle listing application. Owners list their cars and bikes, renters search the listings, and the two can message each other. Owner phone numbers are never shown to renters.

**Stack:** Java 17 · Spring Boot 3.5 · Maven · MySQL · JPA/Hibernate · Thymeleaf · BCrypt

**Live demo:** `http://<EC2-PUBLIC-IP>` (available while the AWS Academy lab session is running)

## System Architecture

![IdleWheels AWS architecture](docs/architecture.png)

1. A user opens `http://<EC2-PUBLIC-IP>` in a browser. The request reaches the EC2 instance because the security group `idlewheels-web-sg` allows inbound HTTP on port 80.
2. The Spring Boot app, run by systemd as `idlewheels.service` with the `prod` profile, handles the request on port 80.
3. The app reads and writes data in MySQL 8.0 over JDBC on `localhost:3306`. MySQL runs on the same instance, and its port is not open to the internet.
4. Uploaded listing photos are saved to `/home/ubuntu/uploads` on the instance's EBS volume and served by the app.

## Features

- Owner and renter accounts with BCrypt-hashed passwords
- Vehicle and listing management for owners: create, edit, deactivate, and reactivate listings
- Listing search with filters and pagination
- Messaging between renters and owners, with unread badges
- Photo uploads for listings (JPEG, PNG, or WEBP, up to 5 MB)

## Screenshots

Taken from the deployed app on AWS EC2.

**Search:** renters browse available cars and bikes with price per day and city.

![Search page with available vehicles](docs/screenshots/search.png)

**My vehicles:** owners keep their cars and bikes in a garage they can edit.

![Owner's saved vehicles](docs/screenshots/my-vehicles.png)

**My listings:** owners manage their listings and can deactivate or edit them.

![Owner's listings with Edit and Deactivate actions](docs/screenshots/my-listings.png)

**Listing details:** renters see the full listing and message the owner. The owner's phone number is never shown.

![Listing details page with the message form](docs/screenshots/listing-details.png)

**Messaging:** renters and owners talk in a per-listing conversation.

![Conversation between a renter and an owner](docs/screenshots/conversation.png)

## Prerequisites

- JDK 17 or newer
- MySQL 8.0.16 or newer
- Maven is optional; the repository includes the Maven wrapper (`mvnw` / `mvnw.cmd`)

On macOS, you can install MySQL with Homebrew:

```bash
brew install mysql
brew services start mysql
```

## 1. Set up the database

Load the schema as the MySQL root user. It creates the `idlewheels` database and its four tables (`users`, `vehicles`, `listings`, `messages`).

```bash
mysql -u root -p < src/main/resources/db/schema.sql
```

Then create an application account. Choose a new local password; don't put it in source code or commit it.

```sql
CREATE USER 'idlewheels_app'@'localhost' IDENTIFIED BY 'REPLACE_WITH_A_NEW_LOCAL_PASSWORD';
GRANT SELECT, INSERT, UPDATE, DELETE ON idlewheels.* TO 'idlewheels_app'@'localhost';
```

If the account already exists, use `ALTER USER` instead of `CREATE USER`.

## 2. Run the app

Set the database password as an environment variable, then start the app from the folder that contains `pom.xml`.

**macOS / Linux:**

```bash
read -s DB_PASSWORD && export DB_PASSWORD
./mvnw spring-boot:run
```

If you get `permission denied`, run `chmod +x mvnw` first.

**Windows (PowerShell):**

```powershell
$env:DB_PASSWORD = Read-Host 'Enter the idlewheels_app MySQL password'
.\mvnw.cmd spring-boot:run
```

Open <http://localhost:8081>. Stop the server with Ctrl+C.

### Configuration

The `dev` profile is active by default. You can override its settings with these environment variables:

| Variable | Default | Purpose |
| --- | --- | --- |
| `DB_URL` | `jdbc:mysql://localhost:3306/idlewheels` | JDBC connection URL |
| `DB_USERNAME` | `idlewheels_app` | Database user |
| `DB_PASSWORD` | *(empty)* | Database password (required) |
| `SESSION_COOKIE_SECURE` | `false` | Set to `true` only when serving over HTTPS |

The `prod` profile (`application-prod.properties`) has no defaults: you must set `DB_URL`, `DB_USERNAME`, and `DB_PASSWORD`. In production, serve the app over HTTPS and turn on secure cookies.

## 3. Run the tests

The test suite uses a separate `idlewheels_test` database, so it never touches your development data. Hibernate runs with `ddl-auto=validate` in tests, which means it checks the tables but never creates or changes them. Set up the test database once.

**macOS / Linux:**

```bash
mkdir -p target
sed 's/idlewheels/idlewheels_test/g' src/main/resources/db/schema.sql > target/schema-test.sql
mysql -u root -p < target/schema-test.sql
mysql -u root -p -e "GRANT SELECT, INSERT, UPDATE, DELETE ON idlewheels_test.* TO 'idlewheels_app'@'localhost';"
```

**Windows (PowerShell):**

```powershell
New-Item -ItemType Directory -Force target | Out-Null
(Get-Content .\src\main\resources\db\schema.sql -Raw).Replace('idlewheels', 'idlewheels_test') |
    Set-Content .\target\schema-test.sql
cmd /c "mysql -u root -p < target\schema-test.sql"
mysql -u root -p -e "GRANT SELECT, INSERT, UPDATE, DELETE ON idlewheels_test.* TO 'idlewheels_app'@'localhost';"
```

Then set the test password and run the tests:

```bash
read -s TEST_DB_PASSWORD && export TEST_DB_PASSWORD   # Windows: $env:TEST_DB_PASSWORD = Read-Host 'Password'
./mvnw test                                          # Windows: .\mvnw.cmd test
```

You can also set `TEST_DB_URL` and `TEST_DB_USERNAME`.

## Deploying on AWS EC2

The app runs on a single EC2 instance, with MySQL on the same instance. On first boot, [`deploy/ec2-user-data.sh`](deploy/ec2-user-data.sh) sets everything up and logs to `/var/log/idlewheels-setup.log`:

- adds a 2 GiB swap file and installs OpenJDK 17, MySQL Server 8.0, and Git
- clones this repository's `main` branch to `/opt/idlewheels` and loads `src/main/resources/db/schema.sql`
- creates the `idlewheels_app` MySQL user with a random password generated on the server
- writes `/etc/idlewheels.env` (root only) with `SPRING_PROFILES_ACTIVE=prod`, `SERVER_PORT=80`, `DB_URL`, `DB_USERNAME`, and `DB_PASSWORD`
- builds the JAR and starts it as the systemd service `idlewheels.service`

`SERVER_PORT=80` overrides `server.port=8080` from `application-prod.properties`. The service runs as the `ubuntu` user and gets permission to bind port 80 through `CAP_NET_BIND_SERVICE`. The script builds whatever is on `main` at boot time, so push your changes before launching.

### 1. Launch the instance

In the AWS Academy lab, open EC2 in `us-east-1` and choose **Launch instance** with these settings:

| Setting | Value |
| --- | --- |
| Name | `idlewheels` |
| AMI | Ubuntu Server 24.04 LTS |
| Instance type | `t3.small` (2 vCPU, 2 GiB) |
| Key pair | `vockey` |
| Network | Default VPC, public subnet, auto-assign public IP enabled |
| Storage | 20 GiB gp3 |
| User data | Paste the contents of `deploy/ec2-user-data.sh` under **Advanced details** > **User data** |

### 2. Create the security group rules

On the same page, under **Network settings**, create a security group named `idlewheels-web-sg` with only these inbound rules, then choose **Launch instance**:

| Type | Port | Source |
| --- | --- | --- |
| HTTP | 80 | `0.0.0.0/0` |
| SSH | 22 | The EC2 Instance Connect address range for `us-east-1` (prefix list `com.amazonaws.us-east-1.ec2-instance-connect`) |

Don't open the MySQL port (3306). The app reaches MySQL on `localhost`.

### 3. Wait for first boot and check the setup

The first boot takes several minutes because the instance builds the app. Connect through **EC2** > **Instances** > `idlewheels` > **Connect** > **EC2 Instance Connect**, then run:

```bash
sudo tail /var/log/idlewheels-setup.log
systemctl status idlewheels mysql
```

Setup is finished when the log ends with `IDLEWHEELS SETUP DONE` and both services show `active (running)`.

### 4. Open the app

Open `http://<EC2-PUBLIC-IP>`, using the **Public IPv4 address** from the instance summary.

The public IP changes when the lab restarts unless an Elastic IP is attached to the instance.

### Alternative: deploy with CloudFormation

[`infra/cloudformation/idlewheels-ec2.yaml`](infra/cloudformation/idlewheels-ec2.yaml) creates the same setup in one step: the `idlewheels-web-sg` security group (HTTP 80, SSH 22) and the `idlewheels` instance (Ubuntu 24.04, `t3.small`, 20 GiB gp3) with the first-boot script from `deploy/ec2-user-data.sh` as user data. It creates no IAM roles. The latest Ubuntu 24.04 AMI is looked up automatically; if your account can't read that public SSM parameter, set `AmiId` to an Ubuntu 24.04 AMI ID for your region.

Either way, open **CloudFormation** > **Create stack** > **With new resources (standard)**, then:

- **Upload a template file**: choose `infra/cloudformation/idlewheels-ec2.yaml`, name the stack `idlewheels`, keep the default parameters, and create it.
- **Sync from Git**: connect your GitHub account, pick this repository and branch, and use [`infra/cloudformation/deployment.yaml`](infra/cloudformation/deployment.yaml) as the deployment file. Git sync needs a CodeConnections connection and an IAM role for CloudFormation, which some lab accounts don't allow. If it's blocked, use the upload option.

When the stack shows `CREATE_COMPLETE`, the **Outputs** tab shows `WebsiteURL`. The instance still needs several minutes to build the app; setup is done when `/var/log/idlewheels-setup.log` ends with `IDLEWHEELS SETUP DONE`. Deleting the stack removes the instance and its security group.

## Security notes

- Each login starts a new session, and session cookies are HttpOnly and SameSite.
- Every POST request requires a session CSRF token.
- Login attempts are rate-limited in memory, by email and by IP address.
- Uploaded photos are stored as local files under `uploads/` (`dev` profile) or `/home/ubuntu/uploads` (`prod` profile). Only JPEG, PNG, and WEBP files up to 5 MB are accepted.
- Keep credentials in environment variables, never in committed files. If a database password has ever been pasted into a chat or committed, change it.

## Manual smoke test

1. Register an owner and a renter in separate browser sessions.
2. As the owner, add a car or bike, create a listing with a valid date range, and check that it appears in search.
3. Edit, deactivate, and reactivate a listing that hasn't expired. Check that an expired listing can't be reactivated.
4. As the renter, filter and page through the results, open a listing, and send a message. Check that the owner's phone number isn't shown.
5. Reply as the owner and check the unread badge. Check that the conversation is read-only once its listing has expired or been deactivated.
6. Edit the profile fields, and check that changing the password requires the current password.
7. Upload an invalid vehicle photo, and check that the form shows an error and no file is saved.
