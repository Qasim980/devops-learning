# 🐳 Docker Module

Part of my **[CoderCo](https://coderco.io) DevOps bootcamp** journey.

This module covers containers and Docker: building and running images, connecting containers, running multi-container apps with Docker Compose, storing images in registries (Docker Hub and AWS ECR) and the basics of orchestration.

---

## 📁 What's in this folder

```
05-docker/
├── README.md            ← you are here
├── notes/
│   ├── fundamentals.md  ← Part 1: Fundamentals
│   └── advanced.md      ← Part 2: Beyond a single container
└── Challenge/           ← hands-on module challenge: Turnstile 🎟️
```

---

## 📝 [notes/](notes/)

My write-up of everything I learned in this module, split into two parts.

### [Part 1: Fundamentals](notes/fundamentals.md)
- What containers are and the problem they solve
- Docker's main parts (Engine, Hub, Compose)
- Images vs containers
- Containers vs virtual machines
- Writing a Dockerfile
- The build → run workflow
- Command cheat sheet and glossary

### [Part 2: Beyond a single container](notes/advanced.md)
- Docker networking (bridge, host, none, custom networks)
- Running multi-container apps with Docker Compose
- Pushing and pulling images with Docker Hub and AWS ECR
- Shrinking images with multi-stage builds
- Orchestration: Docker Swarm vs Kubernetes
- Command cheat sheet and glossary

---

## 🛠️ [Challenge/](Challenge/)

### 🎟️ Turnstile: multi-container app (Nginx + Flask + Redis)

> *Click through. Get counted.*

A visit counter built from three containers managed by Docker Compose. Nginx receives each request and passes it to a Python Flask app, which stores the count in Redis. The pages are styled HTML templates that show your visitor number and which container served you. **[Full write-up →](Challenge/README.md)**

```
Browser ──► nginx :5003 ──► web (Flask) :5003 ──► redis :6379 ──► 💾 redis-data
            └──────────────── Compose network ────────────────┘
```

**What I used:**
- A Dockerfile for the Flask app, plus the official `nginx` and `redis` images
- Docker Compose to define, build and connect all three services
- Compose's built-in DNS, so Nginx reaches Flask as `web` and Flask reaches Redis as `redis`
- A named volume (`redis-data`) so the visit count survives `docker compose down`
- Environment variables (`REDIS_HOST`, `REDIS_PORT`) instead of hard-coded connection details
- Flask Jinja templates for the home and counter pages
- A `.dockerignore` file to keep unneeded files out of the image

**Key design decisions:**
- Only Nginx is published to the host. Flask uses `expose`, and Redis stays internal because it has no password by default.
- The Redis `INCR` command keeps the counter correct even with several Flask instances.
- Flask binds to `0.0.0.0` so it accepts traffic from outside its container.
- Dependencies are installed before the code is copied in, so editing `app.py` doesn't reinstall every package.

**Highlights from debugging:**
- A container started with plain `docker run` couldn't resolve `redis`, because it sits on the default network instead of the Compose network.
- Port 5000 was taken by macOS AirPlay Receiver. I found it with `lsof` and moved the app to 5003.
- An old pre-built image was serving stale code. I switched to `build:` and checked the code with `docker compose exec`.
- The container IP `172.18.0.3` wouldn't load in the browser. On macOS, Docker Desktop runs containers in a VM, so you go through `localhost` instead.

**How to run it:**

```bash
cd Challenge
docker compose up --build
```

Then open `http://localhost:5003/` for the home page, or `http://localhost:5003/count` to pass through the turnstile and increase the count.

---

## 🧠 Key skills from this module

- Packaging an application and its dependencies into a portable image
- Writing clean, efficient Dockerfiles
- Running and debugging containers (`docker logs`, `docker inspect`)
- Connecting containers over custom networks
- Defining multi-container apps as code with Docker Compose
- Publishing images to public (Docker Hub) and private (AWS ECR) registries
- Troubleshooting real problems: port conflicts, container DNS, stale images

---

## 🔗 Where this leads

Docker is the foundation for the next modules in my roadmap: **AWS** (ECR and ECS), **Terraform**, **CI/CD with GitHub Actions** (building and pushing images automatically), **Kubernetes**, and the final **ECS project** that brings them all together.
