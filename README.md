# IdleWheels

IdleWheels is a Spring Boot vehicle listing application. Owners list their cars and bikes, renters search the listings, and the two can message each other. Owner phone numbers are never shown to renters.

**Stack:** Java 17 · Spring Boot 3.5 · Maven · MySQL · JPA/Hibernate · Thymeleaf · BCrypt

**Live demo:** `http://<EC2-PUBLIC-IP>:8080`

## System Architecture

![IdleWheels AWS architecture](docs/architecture.png)

- Owners and renters use a web browser. Their HTTP requests enter the VPC through the Internet Gateway on port 8080.
- An Amazon EC2 instance (Ubuntu) in a public subnet runs the packaged Spring Boot JAR with the `prod` profile, listening on port 8080.
- The app reads and writes users, vehicles, listings, and messages in Amazon RDS for MySQL, in a private subnet, over JDBC on port 3306.
- Listing photos are stored on the EC2 instance's EBS volume at `/home/ubuntu/uploads`.
- Security groups limit traffic: SG-web (EC2) allows inbound 8080 and 22, and SG-db (RDS) allows 3306 only from SG-web.
- Team members access AWS through their own least-privilege IAM users, not the root account.

## Features

- Owner and renter accounts with BCrypt-hashed passwords
- Vehicle and listing management for owners: create, edit, deactivate, and reactivate listings
- Listing search with filters and pagination
- Messaging between renters and owners, with unread badges
- Photo uploads for listings (JPEG, PNG, or WEBP, up to 5 MB)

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

## Deploying on AWS

These steps match the [architecture above](#system-architecture) and the settings in `src/main/resources/application-prod.properties`: the app listens on port 8080, stores photos in `/home/ubuntu/uploads`, runs Hibernate with `ddl-auto=validate`, and reads its database settings only from `DB_URL`, `DB_USERNAME`, and `DB_PASSWORD`. Replace every `<PLACEHOLDER>` with your own value, and keep real hostnames, IP addresses, and passwords out of the repository.

### 1. Create the security groups

Create both groups in the same VPC.

| Group | Inbound rule | Source |
| --- | --- | --- |
| SG-web (EC2) | Custom TCP 8080 | `0.0.0.0/0` (public demo) |
| SG-web (EC2) | SSH 22 | Your own IP address only |
| SG-db (RDS) | MySQL/Aurora 3306 | SG-web (select the security group, not an IP range) |

### 2. Launch the EC2 instance

1. Launch an Ubuntu instance in a public subnet, attach SG-web, and choose or create a key pair.
2. Note its public IPv4 address (`<EC2-PUBLIC-IP>`).
3. Connect and install Java 17 and the MySQL client:

```bash
ssh -i <KEY-FILE>.pem ubuntu@<EC2-PUBLIC-IP>
sudo apt update
sudo apt install -y openjdk-17-jre-headless mysql-client
mkdir -p /home/ubuntu/uploads
```

### 3. Create the RDS MySQL instance

1. Create an Amazon RDS for MySQL 8.0 instance in the same VPC as the EC2 instance.
2. Set **Public access** to **No**, place it in a private subnet group, and attach SG-db.
3. Choose a master username and password. Leave the initial database name empty, because `schema.sql` creates the `idlewheels` database.
4. When the instance is available, copy its endpoint (`<RDS-ENDPOINT>`).

### 4. Load the schema into RDS

RDS is not publicly reachable, so load the schema from the EC2 instance. Copy the schema file up from your machine:

```bash
scp -i <KEY-FILE>.pem src/main/resources/db/schema.sql ubuntu@<EC2-PUBLIC-IP>:~/
```

Then, on the EC2 instance, load it with the master user:

```bash
mysql -h <RDS-ENDPOINT> -P 3306 -u <RDS-MASTER-USERNAME> -p < ~/schema.sql
```

Create the application account. Choose a new password; don't reuse the master password or commit it.

```bash
mysql -h <RDS-ENDPOINT> -P 3306 -u <RDS-MASTER-USERNAME> -p
```

```sql
CREATE USER 'idlewheels_app'@'%' IDENTIFIED BY 'REPLACE_WITH_A_NEW_PASSWORD';
GRANT SELECT, INSERT, UPDATE, DELETE ON idlewheels.* TO 'idlewheels_app'@'%';
```

SG-db already limits connections to SG-web, so `'%'` does not open the database to the internet.

### 5. Build the JAR and copy it to EC2

On your machine, from the folder that contains `pom.xml`:

```bash
./mvnw clean package -DskipTests
```

```bash
scp -i <KEY-FILE>.pem target/IdleWheels-0.0.1-SNAPSHOT.jar ubuntu@<EC2-PUBLIC-IP>:~/
```

### 6. Run the app on EC2

On the EC2 instance, set the profile and database variables, then start the JAR:

```bash
export SPRING_PROFILES_ACTIVE=prod
export DB_URL='jdbc:mysql://<RDS-ENDPOINT>:3306/idlewheels'
export DB_USERNAME=idlewheels_app
read -s DB_PASSWORD && export DB_PASSWORD
nohup java -jar ~/IdleWheels-0.0.1-SNAPSHOT.jar > ~/idlewheels.log 2>&1 &
```

`nohup` keeps the app running after you close the SSH session. Check `~/idlewheels.log` if it doesn't start, then open `http://<EC2-PUBLIC-IP>:8080`.

This setup serves plain HTTP on port 8080, so leave `SESSION_COOKIE_SECURE` at its default of `false`; with `true`, browsers would drop the session cookie and login would fail. For a real production deployment, put HTTPS in front of the app and then set `SESSION_COOKIE_SECURE=true`.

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
