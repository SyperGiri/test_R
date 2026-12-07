# Space Cyber Incidents Database

## Описание проекта

Систематизация инцидентов информационной безопасности в космических системах на основе открытых данных (OSINT).

## Цели

- Создать структурированную базу данных инцидентов ИБ в космосе
- Разработать типологию инцидентов
- Проанализировать динамику и паттерны атак
- Подготовить научно-аналитическую статью

## Структура проекта

- `docs/` - методология и справочники
- `data/` - данные (raw, processed, external)
- `R/` - скрипты пайплайна
- `reports/` - Quarto отчеты
- `output/` - финальные артефакты

## Быстрый запуск из сохранённого среза

Откройте `space-cyber-incidents.Rproj` в RStudio. Для графиков установите зависимости один раз.

```r
install.packages(c("dplyr", "ggplot2", "stringr"))
```

## Запустить проект через Docker

Основной способ запуска — Docker. Он содержит R, необходимые библиотеки, установленный пакет и Quarto. Устанавливать R, RStudio или Quarto на компьютер отдельно не требуется.

Доступны два режима:

| Режим | Что выполняется | Интернет во время запуска |
|---|---|---|
| `snapshot` (по умолчанию) | Анализ опубликованного среза, аудит, экспорт, четыре графика и два HTML-отчёта | Не требуется после сборки образа |
| `full` | Новый сбор OSINT, очистка, классификация и все последующие этапы | Требуется |

Для первого знакомства рекомендуется `snapshot`. Новый сбор не гарантирует совпадения с опубликованными числовыми результатами: содержание и доступность источников меняются.

### Шаг 1. Установить Docker

**Windows:** скачайте [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/) с официального сайта. Следуйте инструкции установщика; при необходимости включите аппаратную виртуализацию и WSL 2. Если потребуется установить WSL, откройте PowerShell от имени администратора, выполните `wsl --install` и перезагрузите компьютер. Откройте Docker Desktop, дождитесь запуска движка Linux-контейнеров.

**Linux:** установите [Docker Engine](https://docs.docker.com/engine/install/) для своего дистрибутива. Команды ниже предполагают, что текущий пользователь имеет право запускать Docker; при необходимости используйте `sudo` согласно документации.

**macOS:** установите [Docker Desktop](https://docs.docker.com/desktop/setup/install/mac-install/). Для архитектур, отличных от x86-64, доступность всех зависимостей нужно проверять отдельно.

Проверка в PowerShell (Windows) или терминале (Linux/macOS):

```sh
docker version
```

Должны отображаться сведения о Client и Server. Если Server недоступен, проверьте, запущен ли Docker.

### Шаг 2. Скачать проект

1. Откройте [репозиторий](https://github.com/Pelmshk/space-cyber-incidents).
2. Нажмите **Code → Download ZIP**.
3. Распакуйте архив полностью, например в `C:\Projects\space-cyber-incidents-main`.
4. Откройте распакованную папку, в которой находятся `DESCRIPTION`, `Dockerfile` и `README.md`. Убедитесь, что есть папки `scripts`, `reports` и `data/processed`.
5. В Windows щёлкните правой кнопкой мыши в свободной области папки и выберите «Открыть в терминале» (PowerShell). В Linux/macOS откройте терминал в этой папке.

При наличии Git вместо ZIP можно выполнить:

```sh
git clone https://github.com/Pelmshk/space-cyber-incidents.git
cd space-cyber-incidents
```

### Шаг 3. Собрать Docker-образ

Выполните из корня проекта:

```sh
docker build -t spacecyber:local .
```

Точка в конце обязательна. Команда устанавливает пакет и его зависимости внутри образа. При первой сборке требуется интернет, свободное место на диске и время на загрузку и установку зависимостей. Повторять сборку необходимо после изменения файлов проекта. Если сборка завершилась ошибкой, не переходите к следующему шагу.

### Шаг 4. Запустить анализ сохранённых данных

**Windows, PowerShell:**

```powershell
New-Item -ItemType Directory -Force results | Out-Null
docker run --rm --network none --mount "type=bind,source=$($PWD.Path)\results,target=/results" spacecyber:local
```

**Linux/macOS, Bash:**

```bash
mkdir -p results
docker run --rm --network none --user "$(id -u):$(id -g)" -e HOME=/tmp --mount "type=bind,source=$PWD/results,target=/results" spacecyber:local
```

Параметр `--mount` связывает каталог компьютера с каталогом контейнера. Поэтому результаты сохраняются после завершения контейнера, даже с `--rm`. Параметр `--network none` отключает сеть именно при анализе сохранённого среза.

### Шаг 5. Открыть результаты

В папке `results` появится новый подкаталог с префиксом `snapshot-`. Откройте в нём `reports/report.html` двойным щелчком. Краткое резюме находится в `reports/exec-summary.html`. HTML содержит встроенные графики и ресурсы; R для просмотра не нужен.

Успешное завершение отмечается файлом `RUN_COMPLETE.txt` и сообщением `SUCCESS` в терминале. Если этого файла нет, запуск завершился не полностью; проверьте последнее сообщение об ошибке.

## 2. Сбор нового среза

После успешного выполнения быстрого запуска можно собрать новые данные.

**Windows, PowerShell:**

```powershell
docker run --rm --mount "type=bind,source=$($PWD.Path)\results,target=/results" spacecyber:local full /results
```

**Linux/macOS, Bash:**

```bash
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp --mount "type=bind,source=$PWD/results,target=/results" spacecyber:local full /results
```

Результаты записываются в отдельную папку `full-...`. Скрипт последовательно вызывает функции установленного пакета: сбор, очистку, классификацию, аудит, экспорт и визуализацию. После этого Quarto собирает отчёты. Запуск может быть длительным, поскольку выполняются сетевые запросы к RSS, GDELT и другим источникам, а также возможны запросы полных текстов. При недоступности источников полнота корпуса может измениться. Исходный сохранённый срез не перезаписывается.

## 3. Что находится в результатах

Пути ниже относятся к новому каталогу `results/snapshot-...` или `results/full-...`, а не к исходным файлам GitHub.

| Путь | Назначение |
|---|---|
| `data/raw/` | Сырые данные (только новый сбор) |
| `data/processed/corpus_mentions_v1.rds` | Очищенный корпус публикаций |
| `data/processed/corpus_mentions_v1.csv` | Корпус в табличном формате |
| `data/processed/incidents_verified_v1.rds` | Автоматически отобранные кандидаты |
| `output/space_cyber_db.sqlite` | База кандидатов; таблицы `incidents`, `incident_sources` |
| `output/space_cyber_db.csv` | Таблица кандидатов для Excel/LibreOffice |
| `output/space_cyber_db.parquet` | Колоночная выгрузка кандидатов |
| `output/audit_exports.csv` | Сверка количества строк корпуса в разных форматах |
| `output/audit_dates.csv` | Полнота дат по каналам сбора |
| `output/figures/fig1_timeline.png` | Распределение по месяцам публикации |
| `output/figures/fig2_vectors.png` | Распределение по векторам |
| `output/figures/fig3_targets.png` | Распределение по категориям целей |
| `output/figures/fig4_segments.png` | Распределение по сегментам |
| `reports/report.html` | Основной HTML-отчёт |
| `reports/exec-summary.html` | Краткое резюме |
| `run_info.txt`, `RUN_COMPLETE.txt` | Сведения о запуске и признак успешного завершения |

Файл `corpus_mentions_v1.sqlite` в исходном срезе — исторический экспорт **корпуса публикаций**; новый `space_cyber_db.sqlite` — экспорт **кандидатов**. Это разные наборы. Статус `unchecked` в аудите допустим, если исторический SQLite отсутствует; `mismatch` означает, что число строк не совпало и нужна проверка. Скрипт дополнительно сверяет количество кандидатов в новых SQLite, CSV и Parquet с RDS.

## 4. Запуск как R-пакет (альтернатива Docker)

Если Docker использовать нельзя, установите [R](https://cran.r-project.org/) версии не ниже 4.3.0 и [Quarto](https://quarto.org/docs/get-started/). Для удобства можно также установить [RStudio Desktop](https://posit.co/download/rstudio-desktop/). Откройте `space-cyber-incidents.Rproj` и выполните в консоли R из корня скачанного репозитория:

```r
install.packages(c("remotes", "rmarkdown", "knitr"))
remotes::install_local(".", dependencies = NA, upgrade = "never", build_vignettes = FALSE)
library(spacecyberincidents)
packageVersion("spacecyberincidents")
```

Установка из GitHub (если нужны только функции пакета, без файлов полного среза и отчётов):

```r
install.packages("remotes")
remotes::install_github("Pelmshk/space-cyber-incidents", upgrade = "never")
```

Для полного запуска с файлами репозитория откройте терминал в его корне, проверьте `Rscript --version` и `quarto --version`, затем выполните:

```sh
Rscript --vanilla scripts/run.R snapshot
```

Для нового сбора замените `snapshot` на `full`. Если `Rscript` не найден в Windows, выполните в консоли RStudio (из корня проекта):

```r
system2(file.path(R.home("bin"), "Rscript"), c("--vanilla", "scripts/run.R", "snapshot"))
```

Необходимо, чтобы команда `quarto` была доступна дочернему процессу (при необходимости перезапустите RStudio после установки Quarto).

Для работы с отдельными функциями:

```r
audit <- spacecyberincidents::audit_snapshot("data/processed")
print(audit$exports)
spacecyberincidents::plot_eda("data/processed", "results/manual/figures")
```

Функции по умолчанию используют временные каталоги R, поэтому для постоянного хранения результатов передавайте пути явно. Не запускайте файлы реализации из `R/` через `source()` — это код установленного пакета.

## 5. Как понимать данные

`data/processed/` содержит опубликованный исследовательский срез (при наличии в скачанной версии). Встроенные наборы `data/*.rda` в версии 0.1.0, сформированные скриптом `data-raw/01_build_datasets.R`, — демонстрационные примеры из трёх искусственных записей; они не заменяют реальный срез. Их нельзя использовать для выводов о числе атак.

Записи с высокой эвристической уверенностью не обязательно являются независимо подтверждёнными инцидентами. Для научных выводов требуется экспертная проверка связи с космической системой, даты, типа события и независимости источников. График по месяцам отражает даты публикаций, а не обязательно даты атак.

## 6. Структура кода

| Путь | Назначение |
|---|---|
| `DESCRIPTION`, `NAMESPACE` | Метаданные пакета и публичные функции |
| `R/01_collect_osint.R` | `collect_osint()` — сбор |
| `R/02_parse_and_clean.R` | `parse_and_clean()` — очистка |
| `R/03_verify_merge_label.R` | `verify_merge_label()` — группировка и классификация |
| `R/05_export_db.R` | `export_db()` — экспорт |
| `R/06_eda_and_viz.R` | `plot_eda()` — графики |
| `R/07_audit_snapshot.R` | `audit_snapshot()` — аудит |
| `data/`, `data-raw/` | Наборы пакета и скрипт их подготовки |
| `vignettes/`, `man/` | Пользовательская и справочная документация |
| `reports/` | Quarto-отчёты |
| `scripts/run.R` | Сценарий запуска установленного пакета |
| `Dockerfile` | Сборка окружения |
| `_pkgdown.yml`, `.sourcecraft/ci.yaml` | Настройки сайта и CI |

## 7. Если возникла ошибка

| Сообщение | Что делать |
|---|---|
| `docker` не найден | Установить Docker, перезапустить терминал |
| `Cannot connect to the Docker daemon` | Запустить Docker Desktop/движок Docker |
| `Dockerfile` не найден | Перейти в корень распакованного проекта |
| `Cannot copy input files` | Проверить наличие RDS и CSV в `data/processed/`; скачать полный срез. Не подменять его демонстрационными данными |
| Ошибка установки `arrow` или другой библиотеки | Проверить интернет и лог сборки; передать разработчикам точное сообщение |
| `Quarto failed` | Проверить предшествующую ошибку и наличие файлов QMD и PNG |
| Нет `RUN_COMPLETE.txt` | Открыть лог терминала; не считать неполные результаты завершённым запуском |

Если скачан новый коммит, заново соберите Docker-образ. При обращении к разработчикам укажите ОС, режим запуска, версию/коммит проекта и последнее сообщение об ошибке, не публикуя секреты или ключи доступа.


Эти команды работают с сохранёнными данными и запускаются из корня проекта.

```r
source("R/07_audit_snapshot.R", encoding = "UTF-8")
audit_snapshot()
source("R/06_eda_and_viz.R", encoding = "UTF-8")
```

Аудит сравнивает число строк в выгрузках корпуса и показывает полноту дат. Для проверки SQLite установите `DBI` и `RSQLite`. Статус `unchecked` означает, что файл или нужные пакеты недоступны.

Для отчётов установите пакет `rmarkdown`, затем откройте `reports/report.qmd` или `reports/exec-summary.qmd` в RStudio и нажмите **Render**. Показатели отчётов рассчитываются из сохранённого среза.

## Пересборка из открытых источников

Установите зависимости этапов сбора, очистки и экспорта.

```r
install.packages(c("tidyverse", "httr2", "tidyRSS", "digest", "DBI", "RSQLite", "arrow"))
```

Сбор обращается к внешним источникам, а последующие этапы обновляют локальные данные и графики. Запускайте команды по порядку.

```r
source("R/01_collect_osint.R", encoding = "UTF-8")
source("R/02_parse_and_clean.R", encoding = "UTF-8")
source("R/03_verify_merge_label.R", encoding = "UTF-8")
source("R/05_export_db.R", encoding = "UTF-8")
source("R/06_eda_and_viz.R", encoding = "UTF-8")
```

`corpus_mentions_v1.sqlite` — историческая выгрузка корпуса. Шаг 05 экспортирует набор кандидатов в `output/space_cyber_db.*`.

## Как читать результаты

Автоматически отобранные кластеры в `incidents_verified_v1.rds` — кандидаты для экспертной проверки. Оценка уверенности в коде учитывает число URL и признаки источника. Процедуру подтверждения описывают [критерии включения](docs/inclusion_criteria.md).

Проверку классификатора морского сегмента можно запустить из корня командой `Rscript tests/check-segment.R`.
