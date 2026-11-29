# Основное задание: MedTracker и GitHub Actions

Приложение берётся из существующего `lab2/medtracker`, без второй копии исходного кода.
В `lab7/medtracker` находятся только файлы CI/CD. Workflow:
`.github/workflows/lab7-medtracker.yml` в корне репозитория.

## Как устроена доставка

1. Push в `dev` или `main`, а также PR в `main` запускает `check` на GitHub-hosted runner.
   Собирается Docker-образ текущего исходного кода, запускается отдельный PostgreSQL 17,
   проверяются настройки, отсутствие несохранённых миграций и все тесты `analyses`.
   Временная БД после проверки удаляется.
2. Только после успешных тестов push в `dev` обновляет тестовый стенд через `kornilov-dev`;
   push в `main` — рабочий через `kornilov-deploy`. PR выполняет только тесты.
3. Развёртывание применяет миграции, проверяет PostgreSQL, 18 справочных единиц,
   HTTP 200 страницы входа, заголовок из исходного шаблона, CSRF-форму, CSS и SHA образа.

| Ветка | Compose-проект | Адрес | Том PostgreSQL |
|---|---|---|---|
| dev | lab7-medtracker-dev | http://192.168.1.7:8087/accounts/login/ | lab7-medtracker-dev_database |
| main | lab7-medtracker-prod | http://192.168.1.7:8088/accounts/login/ | lab7-medtracker-prod_database |

У каждого стенда отдельные база данных и сеть. PostgreSQL не публикует порт на хост.
Пароль БД и Django SECRET_KEY генерируются при первом запуске и сохраняются в
`~/.config/lab7-medtracker/dev.env` либо `prod.env` пользователя соответствующего runner
с правами 600. При следующем развёртывании используются те же значения и постоянный том.
Эти файлы не входят в Git. В учебном окружении используется сервер Django с DEBUG=true
для обслуживания CSS, как в предыдущих лабораторных работах.

## Воспроизведение

Подготовка Docker и двух runner описана в [общем README](../README.md).
На нашей ВМ они уже установлены. Дополнительный runner не требуется.
Сборка использует опубликованный образ предыдущей лабораторной и PostgreSQL с закреплёнными
digest; при отсутствии локального кэша Docker загружает их из Docker Hub.

Из корня клонированного репозитория можно проверить приложение вручную:

```bash
bash lab7/medtracker/run.sh check
# Выполнять от пользователя с доступом к Docker.
# Следующие команды вручную создают/обновляют отдельные стенды:
sudo -u lab7-dev -H bash lab7/medtracker/run.sh dev
sudo -u lab7-deploy -H bash lab7/medtracker/run.sh prod
```

Основная демонстрация выполняется через Actions:

```bash
git switch dev
git pull --ff-only origin dev
# Изменить существующий проект lab2/medtracker и проверить diff.
git diff -- lab2/medtracker
git add lab2/medtracker
git commit -m "Лабораторная работа 7: изменение MedTracker в тестовой ветке"
git push origin dev
gh run list --workflow lab7-medtracker.yml --branch dev
# Подставить ID запущенного workflow:
gh run watch RUN_ID --exit-status
curl -fsS http://192.168.1.7:8087/accounts/login/
gh pr create --base main --head dev --title "Лабораторная работа 7: доставка MedTracker" --body "Изменение проверено на тестовом стенде."
# После успешной проверки PR и стенда:
gh pr merge --merge
gh run list --workflow lab7-medtracker.yml --branch main
curl -fsS http://192.168.1.7:8088/accounts/login/
```

Изменение для демонстрации: заголовок реальной формы входа «Вход в MedTracker» заменяется
на «Требуется авторизация в MedTracker». До слияния dev показывает новый заголовок,
main — исходный. После слияния новый заголовок появляется и на рабочем стенде.
Форма авторизации и работа с анализами остаются действующими.

## Диагностика

```bash
gh run list --repo Murlocki/labs --workflow lab7-medtracker.yml
gh run view RUN_ID --repo Murlocki/labs --log-failed
docker ps --filter name=lab7-medtracker-
docker logs lab7-medtracker-dev-web-1 --tail 40
docker logs lab7-medtracker-prod-web-1 --tail 40
```

При ручном запуске используются конфигурационные файлы текущего пользователя,
поэтому постоянные стенды следует обслуживать от тех же пользователей runner:
`lab7-dev` и `lab7-deploy`. Не удаляйте их `.env` при существующих томах PostgreSQL.
Обновление контейнера не удаляет том с пользователями и анализами.

## Проверенные результаты

[Pull Request №2](https://github.com/Murlocki/labs/pull/2) слит после успешных тестов.

- [Исходная main](https://github.com/Murlocki/labs/actions/runs/46281472751) — Success.
- [Ветка dev](https://github.com/Murlocki/labs/actions/runs/46281678682) — Success.
- [Pull Request](https://github.com/Murlocki/labs/actions/runs/46281886544) — Success.
- [Обновлённая main](https://github.com/Murlocki/labs/actions/runs/46281987742) — Success.
