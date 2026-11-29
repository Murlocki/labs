# Лабораторная №7: воспроизведение проверочного примера

Здесь описан проверочный пример методички. Основное задание с существующим Django-проектом MedTracker выполнено отдельно: [файлы и команды воспроизведения](medtracker/README.md). Общий отчёт содержит обе части работы.
Все команды ниже выполняются в Bash на Debian ВМ под обычным пользователем `murlock`;
команды с `sudo` требуют его пароля. Установка runner создаёт двух пользователей,
добавляет их в группу `docker` и устанавливает службы с автозапуском.

На нашей ВМ подготовка уже выполнена. Для повторной демонстрации можно начать с раздела 5.
Установочные скрипты допускают повторный запуск: зарегистрированные runner не заменяются,
работающие службы не перезапускаются, существующий Docker не переустанавливается.
Для проверки уже настроенной ВМ без изменений можно использовать
`sudo bash lab7/scripts/setup-runners.sh --check` и
`sudo bash lab7/scripts/prepare-base-image.sh --check`.

## 1. Файлы

```text
.github/workflows/lab7.yml       # workflow; обязательно в корне репозитория
lab7/
  README.md                      # порядок воспроизведения
  .gitattributes                 # LF для Bash и конфигураций
  compose.yml                    # отдельные Compose-проекты dev/prod
  example/
    Dockerfile                   # nginx с закреплённым digest
    index.html                   # страница, изменяемая в dev
  scripts/
    setup-vm.sh                  # Docker, Compose, Git, Python, GitHub CLI
    prepare-base-image.sh        # загрузка nginx или импорт из кэша k3s
    setup-runners.sh             # установка и регистрация двух runner
    validate.sh                  # проверка HTML и конфигураций
    deploy.sh                    # сборка, развёртывание, HTTP/SHA-проверка
    wait-workflow.sh              # ожидание push-workflow конкретного коммита
  Отчет.docx                     # отчёт со встроенными скриншотами
```

Вспомогательные файлы из `_notes` не нужны. Пароли, токены и ключи runner в репозиторий не входят.

## 2. Подготовить ВМ

Для чистой Debian 12/13 amd64 сначала нужен Git:

```bash
sudo apt-get update
sudo apt-get install -y git
git clone https://github.com/Murlocki/labs.git ~/labs-reproduction
cd ~/labs-reproduction
sudo bash lab7/scripts/setup-vm.sh
sudo bash lab7/scripts/setup-vm.sh --check
```

Можно использовать существующую чистую рабочую копию этого же репозитория вместо
`~/labs-reproduction`. Не удаляйте изменения в старой рабочей копии ради повторения примера.

Установка Docker основана на [официальной инструкции для Debian](https://docs.docker.com/engine/install/debian/).
На проверенной ВМ использовались Docker 29.9.1 и Compose 5.6.0.

## 3. Подготовить базовый образ

```bash
sudo bash lab7/scripts/prepare-base-image.sh
```

В Dockerfile закреплён индекс nginx:
`sha256:583b7f2fce1cdb8da5ad5c39ebd3c33b98b87d493190e548bdee1fa8c619c311`.
Если нужный образ уже есть в Docker, скрипт завершится без изменений.
Если он сохранён в k3s после лабы №6, скрипт экспортирует его, выбирает исходный
манифест `linux/amd64` и импортирует в Docker. Это включает обработку отсутствующих
необязательных attestation-манифестов, с которой столкнулись на нашей ВМ.
На новой ВМ без кэша k3s образ скачивается из Docker Hub.

## 4. Зарегистрировать два runner

Авторизация выполняется владельцем репозитория `Murlocki/labs`:

```bash
gh auth login --hostname github.com --git-protocol https --web --scopes repo,workflow
gh auth status
gh api user --jq .login

export GH_TOKEN="$(gh auth token)"
sudo --preserve-env=GH_TOKEN bash lab7/scripts/setup-runners.sh
unset GH_TOKEN
```

Не вставляйте токен в файлы или коммиты. Он используется для получения временных
регистрационных токенов через API. Инсталлятор не печатает их и не сохраняет в проект.

Скрипт устанавливает runner **2.338.2**, проверяя SHA256 архива
`baebf204307bac6193480852732f0aba2ae97b6c5597c244f4d5558390147c40`.
Подготовка служб выполняется через штатный `svc.sh` из
[инструкции GitHub](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/configure-the-application).

| Назначение | Runner | Метка | Пользователь | Каталог |
|---|---|---|---|---|
| Тестовый стенд | `kornilov-dev` | `devrunner` | `lab7-dev` | `/opt/lab7-runners/dev` |
| Рабочий стенд | `kornilov-deploy` | `deployrunner` | `lab7-deploy` | `/opt/lab7-runners/deploy` |

Проверка:

```bash
sudo systemctl is-active \
  actions.runner.Murlocki-labs.kornilov-dev.service \
  actions.runner.Murlocki-labs.kornilov-deploy.service

gh api repos/Murlocki/labs/actions/runners \
  --jq '.runners[] | {name,status,labels:[.labels[].name]}'
```

Оба runner должны стать `online`. На первом подключении это может занять минуту.
В репозитории должны быть включены Actions. Workflow уже находится в
`.github/workflows/lab7.yml`; переносить его внутрь `lab7` нельзя.

## 5. Повторить полный цикл из текущего состояния

Сейчас и в `main`, и в `dev` сохранён заголовок «Требуется авторизация».
Для повторения сначала верните исходную страницу в `main` отдельным обычным коммитом.
Не используйте reset или force push.

```bash
cd ~/labs-reproduction
git status --short
# Продолжать следует с чистой рабочей копией.
git switch main
git pull --ff-only origin main

python3 - <<'PY'
from pathlib import Path
import re
path = Path('lab7/example/index.html')
text, count = re.subn(r'<h1>[^<]+</h1>', '<h1>Авторизуйтесь</h1>',
                      path.read_text(encoding='utf-8'), count=1)
assert count == 1
path.write_text(text, encoding='utf-8')
PY

git add lab7/example/index.html
git commit -m "Лабораторная работа 7: исходная страница для повторной проверки"
git push origin main
bash lab7/scripts/wait-workflow.sh "$(git rev-parse HEAD)"
curl -fsS http://192.168.1.7:8072/ | grep '<h1>'
```

Ожидается `Авторизуйтесь`. Если исходная страница уже была восстановлена при
предыдущей незаконченной попытке, повторный коммит не нужен: проверьте её workflow и продолжайте.

Подготовьте `dev`, сохранив обычную историю:

```bash
git fetch origin
if git show-ref --verify --quiet refs/heads/dev; then
  git switch dev
  git pull --ff-only origin dev
elif git show-ref --verify --quiet refs/remotes/origin/dev; then
  git switch --track origin/dev
else
  git switch -c dev origin/main
fi
git merge --ff-only origin/main

python3 - <<'PY'
from pathlib import Path
path = Path('lab7/example/index.html')
text = path.read_text(encoding='utf-8')
assert '<h1>Авторизуйтесь</h1>' in text
path.write_text(text.replace('<h1>Авторизуйтесь</h1>',
                             '<h1>Требуется авторизация</h1>'), encoding='utf-8')
PY

git add lab7/example/index.html
git commit -m "Лабораторная работа 7: проверочное изменение страницы в dev"
git push -u origin dev
bash lab7/scripts/wait-workflow.sh "$(git rev-parse HEAD)"

curl -fsS http://192.168.1.7:8071/ | grep '<h1>'
curl -fsS http://192.168.1.7:8072/ | grep '<h1>'
```

До слияния на `8071` должен быть новый заголовок, на `8072` — прежний.
Если `--ff-only` остановился из-за других несогласованных изменений в ветках,
сначала разберите эти изменения; команды намеренно не перезаписывают историю.

Создайте и проверьте Pull Request, затем выполните слияние:

```bash
pr_url=$(gh pr create --repo Murlocki/labs --base main --head dev \
  --title "Лабораторная работа 7: повторная проверка dev → main" \
  --body "Заголовок проверен на тестовом стенде; после слияния проверяется автоматическое рабочее развёртывание.")

# Последующие действия выполняются только при успешных проверках.
gh pr checks "$pr_url" --repo Murlocki/labs --watch --interval 5 &&
  gh pr merge "$pr_url" --repo Murlocki/labs --merge \
    --match-head-commit "$(git rev-parse HEAD)" &&
  git switch main &&
  git pull --ff-only origin main &&
  bash lab7/scripts/wait-workflow.sh "$(git rev-parse HEAD)" &&
  curl -fsS http://192.168.1.7:8072/ | grep '<h1>'
```

Теперь оба стенда должны показывать «Требуется авторизация».
В PR выполняется проверка на GitHub-hosted runner; на ВМ задания развёртывания
выполняются только для push владельца репозитория в `dev` или `main`.

## 6. Локальный запуск без ожидания события GitHub

Из корня репозитория:

```bash
sudo bash lab7/scripts/deploy.sh dev
sudo bash lab7/scripts/deploy.sh prod
```

Это ручная проверка контейнеров; в отчёте CI/CD подтверждается именно запуском Actions.
Не запускайте ручную проверку одновременно с заданиями развёртывания того же окружения.

## 7. Диагностика и остановка

```bash
gh run list --repo Murlocki/labs --workflow lab7.yml
# ID берётся из предыдущей команды:
gh run view RUN_ID --repo Murlocki/labs --log-failed

sudo journalctl -u actions.runner.Murlocki-labs.kornilov-dev.service -n 40 --no-pager
sudo journalctl -u actions.runner.Murlocki-labs.kornilov-deploy.service -n 40 --no-pager
sudo docker ps --filter name=lab7-

# Остановить только проверочные контейнеры лабы №7:
sudo env DEPLOY_ENV=dev APP_PORT=8071 docker compose -f lab7/compose.yml down
sudo env DEPLOY_ENV=prod APP_PORT=8072 docker compose -f lab7/compose.yml down
```

Адреса на нашей ВМ: `http://192.168.1.7:8071/` и `http://192.168.1.7:8072/`.
Если ВМ получила другой IP, используйте его в браузере и обновите ссылки в workflow и `deploy.sh`.

## 8. Как читать статусы Actions

`Success` — задание прошло. Серый `Skipped` — задание не запускалось, потому что
условие `if` не соответствует событию или ветке. Это ожидаемая работа конфигурации:

| Событие | check | test / devrunner | deploy / deployrunner |
|---|---|---|---|
| Push в `dev` | выполняется | выполняется | пропускается |
| Push в `main` | выполняется | пропускается | выполняется |
| Pull Request в `main` | выполняется | пропускается | пропускается |

Проверенные результаты:

- [Исходная main](https://github.com/Murlocki/labs/actions/runs/46273979763) — Success.
- [Тестовая dev](https://github.com/Murlocki/labs/actions/runs/46274207952) — Success.
- [Проверка PR](https://github.com/Murlocki/labs/actions/runs/46274315782) — Success.
- [Main после слияния](https://github.com/Murlocki/labs/actions/runs/46274573752) — Success.

Первый технический запуск [46273716907](https://github.com/Murlocki/labs/actions/runs/46273716907)
был отменён вручную при зависшем скачивании базового образа. У него статус
`Cancelled`, а не `Failure`. После закрепления nginx по digest и подготовки кэша
проверочный цикл успешно выполнен. Отменённый запуск сохранён в истории.

## 9. Основное задание с MedTracker

Исходный проект: `lab2/medtracker`. Конфигурации доставки: `lab7/medtracker`.
Workflow: `.github/workflows/lab7-medtracker.yml`. Подробности — в [инструкции основной части](medtracker/README.md).

Проверены сборка, 32 теста на PostgreSQL 17, доставка изменения dev → PR → main, вход пользователя и сохранность созданного до обновления анализа.

- [Исходная main](https://github.com/Murlocki/labs/actions/runs/46281472751) — Success.
- [Изменение в dev](https://github.com/Murlocki/labs/actions/runs/46281678682) — Success.
- [Тесты Pull Request №2](https://github.com/Murlocki/labs/actions/runs/46281886544) — Success.
- [Доставка обновлённой main](https://github.com/Murlocki/labs/actions/runs/46281987742) — Success.

Стенды: http://192.168.1.7:8087/accounts/login/ (dev), http://192.168.1.7:8088/accounts/login/ (main).
