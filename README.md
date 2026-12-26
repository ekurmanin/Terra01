# Домашнее задание к занятию «Введение в Terraform»

## Окружение

- Windows 10 Pro 22H2, PowerShell 5.1; рабочий каталог `C:\DevOps Lab\Terra\01`.
- Terraform `v1.16.7` (был на компе от другого проекта) и `v1.12.2` (скачал для задания в `tools/`, т.к. в коде `required_version = "~>1.12.0"`, а `~> 1.12.0` допускает только `1.12.x`).
- Docker Desktop `29.10.2`, Linux-контейнеры (WSL2 - Ubuntu 26). Вот, интересно для начала сделать на винде - есть другие проекты, хочу вникнуть :)
- Провайдеры: `kreuzwerker/docker v4.7.0`, `hashicorp/random v3.9.1`.
- Прямой доступ к `registry.terraform.io`/`releases.hashicorp.com` закрыт (ну, на самом деле вообще не проблема забрать), поэтому использованы зеркала из `src/.terraformrc`; на Windows CLI-конфиг подключается переменной `TF_CLI_CONFIG_FILE=<путь>\src\.terraformrc` (по умолчанию Terraform на Windows читает `%APPDATA%\terraform.rc`).

Структура репозитория:

```
src/          main.tf исправлен как просили, итог — name = "hello_world"
task2/        задание 2* (Docker daemon на ВМ через SSH) - интересно было сделать без яндекс пока - на винде (по идее, переносится прозрачно)
screenshots/  PNG-скриншоты реальных выводов команд
```

---

## Задание 1

### 1. Зависимости проекта

`terraform init` с зеркалом из `.terraformrc`:

```powershell
$env:TF_CLI_CONFIG_FILE = "C:\DevOps Lab\Terra\01\src\.terraformrc"
cd "C:\DevOps Lab\Terra\01\src"
..\tools\terraform-1.12.2\terraform.exe init
```

![terraform version](screenshots/01-terraform-version.png)

![terraform init](screenshots/02-terraform-init.png)

```text
Initializing the backend...
Initializing provider plugins...
- Finding latest version of kreuzwerker/docker...
- Finding latest version of hashicorp/random...
- Installing kreuzwerker/docker v4.7.0...
- Installed kreuzwerker/docker v4.7.0 (unauthenticated)
- Installing hashicorp/random v3.9.1...
- Installed hashicorp/random v3.9.1 (unauthenticated)
Terraform has created a lock file .terraform.lock.hcl to record the provider
selections it made above.
...
Warning: Incomplete lock file information for providers
...
Terraform has been successfully initialized!
```

Проверка версии скачанного бинарника: `terraform version` → `Terraform v1.12.2 on windows_amd64`; SHA256 архива сверен с `terraform_1.12.2_SHA256SUMS` с зеркала. Все супер.

### 2. Где .gitignore разрешает хранить секреты

Ответ: **`personal.auto.tfvars`** — единственный terraform-файл, явно исключённый в `src/.gitignore` («own secret vars store»). Terraform автоматически загружает файлы `*.auto.tfvars` из рабочего каталога, поэтому секреты из него попадают в переменные без `-var-file`, но не попадают в git.

```gitignore
# own secret vars store.
personal.auto.tfvars
```

Сопутствующее из того же `.gitignore`: `*.tfstate`, `*.tfstate.*` — state тоже секретный (далее в пункте 3); `.terraform*` — кэш провайдеров; `!.terraformrc` — CLI-конфиг специально возвращён в индекс (секретов не содержит).

### 3. Секретное содержимое `random_password` в state

После `terraform apply` (в коде активен только `random_password.random_string`, остальное закомментировано) в `terraform.tfstate`:

```json
"type": "random_password",
"name": "random_string",
"attributes": {
  "bcrypt_hash": "$2a$10$bUlPXGSreWowWiX5ZAekteC8JQZ98S86SKlGVoy3xCTUkOBSZOwB2",
  "id": "none",
  "length": 16,
  "special": false,
  "result": "x5NERCMZ5VmuktRO",
  ...
}
```

**Ключ:** `result` **Значение:** `x5NERCMZ5VmuktRO`

Секретами ресурс считает два ключа: `result` (сам пароль) и `bcrypt_hash` (хеш). В state оба лежат в открытом виде — поэтому `*.tfstate` в `.gitignore`. После `terraform destroy` (в пункте 8) пароль терминирован вместе с ресурсом.

### 4. `terraform validate` после раскоммента блока

Намеренно допущенные в задании ошибки находились в четырёх местах (Terraform показывает их не все сразу, поэтому ниже — по шагам):

![terraform validate](screenshots/03-terraform-validate.png)

1. **`Error: Missing name for resource`** - `resource "docker_image" {` объявлен с одним лейблом. В HCL у ресурса должно быть два лейбла: тип и имя, т.е. `resource "docker_image" "nginx" {`. Из-за этого же валилась ссылка `docker_image.nginx.image_id`.
2. **`Error: Invalid resource name`** - имя `"1nginx"` начинается с цифры. Идентификатор должен начинаться с буквы или `_` и содержать только буквы, цифры, `_`, `-`. Исправил на `"nginx"`.
3. **`Error: Reference to undeclared resource`** - `random_password.random_string_FAKE`,  опечатка в имени ресурса, фактически ресурс называется `random_string`. (HCL чувствителен к регистру.)
4. **`Error: Unsupported attribute`** - атрибут `resulT` написан с заглавной `T`; правильный атрибут, это `result` (Terraform сам подсказывает: `Did you mean "result"?`).

Исправленный фрагмент `src/main.tf` (пункт 5):

```hcl
resource "docker_image" "nginx" {
  name         = "nginx:latest"
  keep_locally = true
}

resource "docker_container" "nginx" {
  image = docker_image.nginx.image_id
  name  = "example_${random_password.random_string.result}"

  ports {
    internal = 80
    external = 9090
  }
}
```

После исправлений:

```text
$ terraform validate
Success! The configuration is valid.
```

### 5. Применение исправленного кода

```powershell
..\tools\terraform-1.12.2\terraform.exe apply -auto-approve
```

![terraform apply fixed](screenshots/05-terraform-apply-fixed.png)

Terraform создал `random_password.random_string`, `docker_image.nginx` (скачан `nginx:latest`, `id=sha256:d7651a0bea498cc758e97b83fd83bfd43971169f4a5ef8009ccda1cec48813e7nginx:latest`) и `docker_container.nginx`.

Вывод `docker ps`:

```text
CONTAINER ID   IMAGE          NAMES                      STATUS         PORTS
bc136ae13def   d7651a0bea49   example_x5NERCMZ5VmuktRO   Up 4 seconds   0.0.0.0:9090->80/tcp
```

Проверка: `http://127.0.0.1:9090/` отвечает `200 OK`. Имя контейнера совпало с `result` из пункта 3: `example_` + `x5NERCMZ5VmuktRO`.

![docker ps fixed](screenshots/04-docker-ps-fixed.png)

### 6. Замена имени контейнера на `hello_world` и `-auto-approve`

В `docker_container.nginx` изменён только `name`:

```hcl
name  = "hello_world"
```

Образ остался `name = "nginx:latest"`. Запуск:

```powershell
..\tools\terraform-1.12.2\terraform.exe apply -auto-approve
```

![terraform apply hello_world](screenshots/06-terraform-apply-hello-world.png)

Так как `name`, это атрибут, требующий замены (`# forces replacement`), Terraform уничтожил старый контейнер и создал новый: `Apply complete! Resources: 1 added, 0 changed, 1 destroyed.` (провайдер v4 показывает `name` как `(sensitive value)`, пока в нём интерполируется `random_password`).

Вывод `docker ps`:

```text
CONTAINER ID   IMAGE          NAMES         STATUS                  PORTS
e2fd82cdbe6f   d7651a0bea49   hello_world   Up Less than a second   0.0.0.0:9090->80/tcp
```

![docker ps hello_world](screenshots/07-docker-ps-hello-world.png)

**Чем опасен `-auto-approve`.** Ключ отключает интерактивное подтверждение плана: Terraform применяет всё, что получилось в плане, без остановки. Опасность в том, что человек не видит план и не может поймать случайное `destroy`/замену ресурсов, например, из-за опечатки в имени (как здесь: смена `name` → destroy+create), дрейфа инфраструктуры, изменённых переменных, не того workspace/каталога или неподготовленного окружения. В проде это может привести к удалению БД, дисков, DNS-записей без права на откат. В CI/CD без ревью это ещё и способ протащить разрушительное изменение «тихо и без санитаров».

**Зачем он нужен.** Для автоматизации, где человека нет: CI/CD-пайплайны, ephemeral-окружения (dev/test), скрипты вроде `terraform destroy` для временного стенда. Безопасная альтернатива для прода: `terraform plan -out=tfplan`, просмотр плана человеком, затем `terraform apply tfplan` — подтверждение не запрашивается, но применяется ровно проверенный план. Если всё же нужен `-auto-approve`, его ставят в пайплайн с правильными политиками, remote state с блокировкой и отдельными правами для прода.

### 8. Уничтожение ресурсов и `terraform.tfstate`

```powershell
..\tools\terraform-1.12.2\terraform.exe destroy -auto-approve
```

```text
Plan: 0 to add, 0 to change, 3 to destroy.
random_password.random_string: Destruction complete after 0s
docker_container.nginx: Destruction complete after 0s
docker_image.nginx: Destruction complete after 0s

Destroy complete! Resources: 3 destroyed.
```

Содержимое `src/terraform.tfstate` после destroy (ресурсов нет, секрет исчез вместе с `random_password`):

```json
{
  "version": 4,
  "terraform_version": "1.12.2",
  "serial": 11,
  "lineage": "415ee154-cc65-3664-5459-8beee5fb474a",
  "outputs": {},
  "resources": [],
  "check_results": null
}
```

`docker ps -a` показывает пусто; `terraform state list`тоже пусто. При этом образ остался:

```text
REPOSITORY   TAG       IMAGE ID       CREATED      SIZE
nginx        latest    d7651a0bea49   7 days ago   244MB
```

![destroy, state, docker](screenshots/08-destroy-state-docker.png)

### 9. Почему `nginx:latest` не удалён

**В коде** у ресурса `docker_image` стоит `keep_locally = true`:

```hcl
resource "docker_image" "nginx" {
  name         = "nginx:latest"
  keep_locally = true
}
```

**В документации** провайдера `kreuzwerker/docker`, ресурс `docker_image`, аргумент `keep_locally`:

> `keep_locally` (Boolean) If true, then the Docker image won't be deleted on destroy operation. If this is false, it will delete the image from the docker local storage on destroy operation.

Источник: [library.tf → kreuzwerker/docker → docs/resources/image](https://library.tf/providers/kreuzwerker/docker/latest/docs/resources/image) (текст из `docs/resources/image.md` провайдера).

Поэтому при `terraform destroy` Terraform удалил контейнер и убрал `docker_image.nginx` из state, но сам образ в локальном хранилище Docker не тронул: `keep_locally = true` запрещает удаление образа. При `keep_locally = false` образ был бы удалён из локального стора. Команда docker rmi нам в помощь :)

---

## Задание 2\* — `mysql:8` на удалённой ВМ через Docker по SSH

### Стенд

Я использовал **WSL2 Ubuntu 26.04.1 LTS** (ядро `6.18.40.1-microsoft-standard-WSL2`) с OpenSSH: Terraform на Windows подключается к нему по `ssh://phantom@127.0.0.1:22`, а Docker CLI внутри WSL работает с Docker daemon `29.10.2`. Вот хотелось пройти такой квест.

Для реальной облачной ВМ в Яндекс **меняется только `personal.auto.tfvars`** (`vm_host`, `vm_user`, `vm_ssh_port`, `vm_ssh_key`); код `main.tf`/`variables.tf` не меняется. Что нужно на реальной ВМ: создать её в web-консоли облака; установить Docker Engine по официальной инструкции (`docker` + пользователь в группе `docker`, выйти и войти); открыть в security group только SSH (22) со своего IP; прописать IP ВМ в `personal.auto.tfvars`. Токен облака в Terraform не передаётся вообще, потому что ВМ создаётся через консоль, а не через Terraform — это рекомендованный в Вашем задании безопасный путь, теперь я в курсе :) Если всё же создавать ВМ через Terraform, токен кладётся в `personal.auto.tfvars` (в `.gitignore`) либо в env/secret store, но не в git!

Подготовка WSL-хоста:

```bash
# ключ ed25519 сгенерирован на Windows: ~/.ssh/id_ed25519_hw01, pub добавлен в
# /home/phantom/.ssh/authorized_keys (700/600, owner phantom)
# /etc/ssh/sshd_config.d/99-hw01.conf:
#   PasswordAuthentication no
#   KbdInteractiveAuthentication no
# docker.sock доступен пользователю phantom (группа docker)
```

Проверка доступа к Docker на «ВМ» по SSH:

```text
PS> ssh -i ~/.ssh/id_ed25519_hw01 phantom@127.0.0.1 "docker ps -a"
CONTAINER ID   IMAGE     COMMAND   CREATED   STATUS    PORTS     NAMES
```

### Подключение Terraform к Docker на ВМ

Провайдер `kreuzwerker/docker` умеет работать с удалённым daemon напрямую по SSH (раздел **Remote Hosts** документации провайдера):

```hcl
provider "docker" {
  host     = "ssh://user@remote-host:22"
  ssh_opts = ["-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null"]
}
```

В коде используется тот же механизм, но с переменными и ключом:

```hcl
provider "docker" {
  host = "ssh://${var.vm_user}@${var.vm_host}:${var.vm_ssh_port}"
  ssh_opts = [
    "-i", pathexpand(var.vm_ssh_key),
    "-o", "IdentitiesOnly=yes",
    "-o", "StrictHostKeyChecking=accept-new",
  ]
}
```

Провайдер поднимает SSH-соединение (`docker system dial-stdio` на удалённой стороне) и работает с Docker daemon ВМ как с локальным: `StrictHostKeyChecking=accept-new` принимает новый host key при первом подключении, но не отключает проверку полностью.

### Код

`task2/main.tf`:

```hcl
terraform {
  required_version = "~>1.12.0"

  required_providers {
    docker = {
      source = "kreuzwerker/docker"
    }
    random = {
      source = "hashicorp/random"
    }
  }
}

# Подключение к Docker daemon на удалённой ВМ через SSH
# (документация провайдера kreuzwerker/docker, раздел Remote Hosts).
provider "docker" {
  host = "ssh://${var.vm_user}@${var.vm_host}:${var.vm_ssh_port}"
  ssh_opts = [
    "-i", pathexpand(var.vm_ssh_key),
    "-o", "IdentitiesOnly=yes",
    "-o", "StrictHostKeyChecking=accept-new",
  ]
}

# Два независимых пароля: для root и для прикладного пользователя wordpress.
resource "random_password" "mysql_root" {
  length           = 24
  special          = true
  override_special = "-_"
}

resource "random_password" "mysql_user" {
  length           = 28
  special          = true
  override_special = "-_"
}

# Суффикс имени контейнера: имя уникально и не содержит пароль.
resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
}

resource "docker_image" "mysql" {
  name         = "mysql:8"
  keep_locally = true
}

resource "docker_container" "mysql" {
  name  = "mysql_${random_string.suffix.result}"
  image = docker_image.mysql.image_id

  env = [
    "MYSQL_ROOT_PASSWORD=${random_password.mysql_root.result}",
    "MYSQL_DATABASE=wordpress",
    "MYSQL_USER=wordpress",
    "MYSQL_PASSWORD=${random_password.mysql_user.result}",
    "MYSQL_ROOT_HOST=%",
  ]

  ports {
    internal = 3306
    external = 3306
    ip       = "127.0.0.1"
  }
}
```

`task2/variables.tf`:

```hcl
variable "vm_host" {
  description = "IP-адрес или DNS-имя ВМ с Docker daemon"
  type        = string
}

variable "vm_user" {
  description = "SSH-пользователь на ВМ"
  type        = string
  default     = "ubuntu"
}

variable "vm_ssh_port" {
  description = "SSH-порт на ВМ"
  type        = number
  default     = 22
}

variable "vm_ssh_key" {
  description = "Путь к приватному SSH-ключу на рабочей станции (допустимо ~)"
  type        = string
  default     = "~/.ssh/id_ed25519"
}
```

`task2/personal.auto.tfvars.example` (в репозитории только пример; реальный `personal.auto.tfvars` добавлен в `task2/.gitignore`):

```hcl
vm_host     = "111.111.111.111"
vm_user     = "ubuntu"
vm_ssh_port = 22
vm_ssh_key  = "~/.ssh/id_ed25519"
```

В моём тестовом прогоне `task2/personal.auto.tfvars` (не коммитится в мой гитхаб) содержал `vm_host = "127.0.0.1"`, `vm_user = "phantom"`, `vm_ssh_key = "C:/Users/EKurmanin/.ssh/id_ed25519_hw01"`.

Пароли в env переданы ровно через интерполяцию в двойных кавычках: `"MYSQL_ROOT_PASSWORD=${random_password.mysql_root.result}"`, `"MYSQL_PASSWORD=${random_password.mysql_user.result}"`. В имя контейнера пароль намеренно не подставлен, для этого есть отдельный `random_string.suffix` (`mysql_${random_string.suffix.result}`), иначе пароль светился бы в `docker ps`/логах.

### Запуск

```powershell
cd "C:\DevOps Lab\Terra\01\task2"
$env:TF_CLI_CONFIG_FILE = "C:\DevOps Lab\Terra\01\task2\.terraformrc"
..\tools\terraform-1.12.2\terraform.exe init
..\tools\terraform-1.12.2\terraform.exe validate
..\tools\terraform-1.12.2\terraform.exe apply -auto-approve
```

![task2 apply](screenshots/09-task2-terraform-apply.png)

Итог: `Apply complete! Resources: 5 added, 0 changed, 0 destroyed.` Созданы `random_password.mysql_root`, `random_password.mysql_user`, `random_string.suffix` (`qoyg39`), `docker_image.mysql` (`mysql:8`, `sha256:40cbe63f35f4ebcf8261d4bf3eceabce8a7d0043fef38b36315206a0c91a60ea`) и контейнер `mysql_qoyg39`.

### Проверка на ВМ

1. Контейнер запущен, порт опубликован только на loopback моей ВМ:

```text
PS> ssh -i ~/.ssh/id_ed25519_hw01 phantom@127.0.0.1 "docker ps -a"
CONTAINER ID   IMAGE          COMMAND                  CREATED          STATUS          PORTS                      NAMES
1d9b9ee0566a   40cbe63f35f4   "docker-entrypoint.s…"   11 seconds ago   Up 10 seconds   127.0.0.1:3306->3306/tcp   mysql_qoyg39

PS> ssh -i ~/.ssh/id_ed25519_hw01 phantom@127.0.0.1 "docker port mysql_qoyg39"
3306/tcp -> 127.0.0.1:3306
```

![task2 docker ps](screenshots/10-task2-docker-ps.png)

`docker logs mysql_qoyg39`:

```text
... [Server] /usr/sbin/mysqld: ready for connections. Version: '8.4.13'  socket: '/var/run/mysqld/mysqld.sock'  port: 3306  MySQL Community Server - GPL.
```

(`mysql:8` сейчас указывает на MySQL 8.4.13, ну это видно из логов контейнера.)

2. Подключение к контейнеру на ВМ и проверка секретных env:

```text
PS> ssh -i ~/.ssh/id_ed25519_hw01 phantom@127.0.0.1 "docker exec mysql_qoyg39 env"
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
HOSTNAME=1d9b9ee0566a
MYSQL_ROOT_HOST=%
MYSQL_PASSWORD=ZFaJbq1nrlTiVy9zB12uChnOCZM_
MYSQL_DATABASE=wordpress
MYSQL_ROOT_PASSWORD=SeAsOz9ozHu2M5hlj0kC60pW
MYSQL_USER=wordpress
GOSU_VERSION=1.19
MYSQL_MAJOR=8.4
MYSQL_VERSION=8.4.13.1-1.el9
MYSQL_SHELL_VERSION=8.4.10-1.el9
HOME=/root
```

![task2 env](screenshots/11-task2-env.png)

3. Проверка, что сгенерированные пароли реально работают (внутри контейнера, без вывода пароля в командную строку):

```text
== login as MYSQL_USER to MYSQL_DATABASE ==
whoami          db
wordpress@%     wordpress
== login as root ==
whoami
root@localhost
```

![task2 mysql auth](screenshots/12-task2-mysql-auth.png)

4. TCP-порт на хосте: `127.0.0.1:3306` слушается; `Test-NetConnection 127.0.0.1 -Port 3306` → `True`.

Показанные пароли одноразовые: ниже стенд терминирован, в state и в Docker их больше нет.

### Очистка стенда

```powershell
..\tools\terraform-1.12.2\terraform.exe destroy -auto-approve
```

```text
Plan: 0 to add, 0 to change, 5 to destroy.
docker_container.mysql: Destruction complete after 1s
...
Destroy complete! Resources: 5 destroyed.
```

![task2 destroy](screenshots/13-task2-destroy.png)

После destroy: `terraform state list` пуст, `terraform.tfstate` содержит `"resources": []`, `docker ps -a` на ВМ пустой. Образ `mysql:8` остался на хосте, т.к. у `docker_image.mysql` стоит `keep_locally = true`

### Замечания по безопасности (что бы я изменил в проде)

- `MYSQL_ROOT_HOST=%` сделан по условию задания и это создаёт `root@'%'`. В проде так нельзя: root только `localhost`, а доступ к БД ограничивать nftables. Здесь риск снижен тем, что порт опубликован как `ip = "127.0.0.1"`, т.е. 3306 не торчит наружу.
- Пароли попадают в `terraform.tfstate` в открытом виде и в `docker inspect` (`env`) и любой перец с доступом к Docker socket или state их видит. Для прода: внешний secret store (HashiCorp Vault), а не state; `sensitive = true` в outputs (не используется) от утечки в state не спасет.
- SSH-ключ для моей лабы создан без парольной фразы; в реальной работе — ключ с passphrase + ssh-agent. `StrictHostKeyChecking=accept-new` безопаснее `no`, но для прода лучше заранее положить host key в `known_hosts` и использовать `StrictHostKeyChecking=yes`.
- Пароли в именах контейнеров/ресурсов - антипаттерн (пример с `example_${random_password...}` из первого задания; в Задачке 2 имя контейнера строится от `random_string`.
