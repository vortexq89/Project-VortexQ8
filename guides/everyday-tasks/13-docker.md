# Docker: everyday tasks

Short answers to the things people do most often with Docker containers: exit codes, logs, a shell inside a container, files, images, cleaning up and Compose.

## Get the exit code of a Docker container

A stopped container keeps the exit code of its last run until you remove it.

```bash
docker ps -a                                             # STATUS shows it: "Exited (1) 2 minutes ago"
docker inspect --format '{{.State.ExitCode}}' web        # only the number, for the container "web"
docker inspect --format '{{.State.ExitCode}} oom={{.State.OOMKilled}} {{.State.Error}} {{.State.FinishedAt}}' web
docker inspect --format '{{.State.ExitCode}}' "$(docker ps -lq)"    # of the container that was made last
docker wait web                                          # waits until it stops, then prints the code
docker run --rm alpine sh -c 'exit 3'; echo $?           # docker run returns the code of the program: 3
docker compose ps -a                                     # the same for the services of Compose
docker events --filter event=die                         # watch containers stop, with their exit code
```

What the numbers mean:

- 0: the program ended without an error.
- 1 or another small number: the program itself reported an error. Read `docker logs --tail 50 web`.
- 125: `docker run` failed before the program started, for example on a wrong option.
- 126: the command was found but could not be run. 127: the command was not found in the image.
- 137: the process was killed (128 + signal 9). It ran out of memory when `OOMKilled` is true, or `docker stop` gave up waiting after 10 seconds.
- 139: the program crashed with a segmentation fault (128 + signal 11).
- 143: the program was stopped with SIGTERM (128 + signal 15), which is what `docker stop` sends first.

With a restart policy the code is the one of the latest run, and `{{.RestartCount}}` says how often the container was started again.

## List, stop and remove Docker containers

```bash
docker ps                               # the running containers
docker ps -a                            # all, also the stopped ones
docker stop web                         # SIGTERM first, SIGKILL after 10 seconds
docker kill web                         # SIGKILL at once
docker start web
docker restart web
docker rm web                           # remove a stopped container
docker rm -f web                        # stop it and remove it
docker container prune                  # remove every stopped container
docker stop $(docker ps -q)             # stop all running containers
```

## See the logs of a Docker container

```bash
docker logs web                         # everything the program wrote to its output
docker logs -f --tail 100 web           # the last 100 lines, then follow
docker logs --since 10m web             # the last ten minutes
docker logs -t web                      # with the time of each line
docker logs web 2>&1 | grep -i error
docker compose logs -f api              # one service of Compose
```

## Open a shell inside a Docker container

```bash
docker exec -it web sh                  # or bash, when the image has it
docker exec -it -u root web bash        # as root
docker exec web env                     # run one command without a shell
docker run --rm -it ubuntu:24.04 bash   # a new container that is removed when you leave
docker run --rm -it --entrypoint sh myimage    # look into an image whose program fails at once
```

`exec` needs a running container. For one that exits right away, start its image with another entry point as in the last line.

## Copy files into and out of a Docker container

```bash
docker cp web:/etc/nginx/nginx.conf ./nginx.conf        # out of the container
docker cp ./index.html web:/usr/share/nginx/html/       # into the container
docker cp web:/var/log/. ./logs/                        # the content of a folder
docker run --rm -v "$PWD":/work -w /work python:3.13 python script.py    # or share a folder
```

`docker cp` also works on a stopped container.

## Build a Docker image and run it with ports and volumes

A file named `Dockerfile` says how the image is made:

```dockerfile
FROM python:3.13-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
CMD ["python", "app.py"]
```

```bash
docker build -t myapp:1.0 .
docker run -d --name myapp -p 8080:8000 -e MODE=production -v mydata:/app/data --restart unless-stopped myapp:1.0
docker images                           # the images on this computer
```

`-p 8080:8000` opens port 8080 of the computer for port 8000 of the container, `-e` sets an environment variable, `-v mydata:/app/data` keeps that folder in a volume that outlives the container, and `-d` runs it in the background.

## Clean up unused Docker images, containers and volumes

```bash
docker system df                        # what takes the space
docker container prune                  # stopped containers
docker image prune                      # images without a name
docker image prune -a                   # every image that no container uses
docker volume prune                     # unused anonymous volumes; add -a for the named ones too
docker builder prune                    # the build cache
docker system prune -a --volumes        # all of the above after one question
```

A removed volume takes its data with it, so read the list before you answer yes.

## Start several services with Docker Compose

A file named `compose.yaml` describes the containers that belong together:

```yaml
services:
  web:
    build: .
    ports:
      - "8080:8000"
    environment:
      DATABASE_HOST: db
    depends_on:
      - db
  db:
    image: postgres:17
    environment:
      POSTGRES_USER: app
      POSTGRES_PASSWORD: change-me
      POSTGRES_DB: app
    volumes:
      - dbdata:/var/lib/postgresql/data
volumes:
  dbdata:
```

```bash
docker compose up -d                    # create and start everything in the background
docker compose ps
docker compose logs -f web
docker compose exec db psql -U app      # a command inside a running service
docker compose up -d --build            # build the images again first
docker compose down                     # stop and remove the containers; -v also removes the volumes
```

The services reach each other by their names, so `web` connects to the database at the host name `db`.
