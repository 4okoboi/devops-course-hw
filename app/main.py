import socket
import time
from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI, HTTPException, Request, Response
from prometheus_client import CONTENT_TYPE_LATEST, generate_latest
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.config import settings
from app.database import Base, engine, get_db
from app.models import Task
from app.schemas import TaskCreate, TaskResponse, TaskUpdate
from app.telemetry import (
    HTTP_REQUEST_DURATION_SECONDS,
    HTTP_REQUESTS_TOTAL,
    TASKS_ACTIVE_GAUGE,
    TASKS_CREATED_TOTAL,
    setup_logging,
    setup_telemetry,
)

logger = setup_logging()


@asynccontextmanager
async def lifespan(_app: FastAPI):
    logger.info("Starting %s on host %s", settings.app_name, socket.gethostname())
    Base.metadata.create_all(bind=engine)
    yield
    logger.info("Shutting down %s", settings.app_name)


app = FastAPI(title="Tasks DevOps Demo API", version="1.0.0", lifespan=lifespan)
setup_telemetry(app, engine)


@app.middleware("http")
async def metrics_and_logging_middleware(request: Request, call_next):
    start = time.perf_counter()
    path = request.url.path
    status_code = 500
    try:
        response = await call_next(request)
        status_code = response.status_code
        return response
    finally:
        duration = time.perf_counter() - start
        if path != "/metrics":
            HTTP_REQUESTS_TOTAL.labels(
                method=request.method,
                path=path,
                status=str(status_code),
            ).inc()
            HTTP_REQUEST_DURATION_SECONDS.labels(
                method=request.method,
                path=path,
            ).observe(duration)
            logger.info(
                "%s %s -> %s (%.4fs)",
                request.method,
                path,
                status_code,
                duration,
            )


@app.get("/")
def root():
    return {
        "service": settings.app_name,
        "pod": socket.gethostname(),
        "status": "ok",
    }


@app.get("/health")
def health(db: Session = Depends(get_db)):
    db.execute(text("SELECT 1"))
    return {"status": "healthy", "pod": socket.gethostname()}


@app.get("/metrics")
def metrics():
    return Response(content=generate_latest(), media_type=CONTENT_TYPE_LATEST)


@app.get("/tasks", response_model=list[TaskResponse])
def list_tasks(db: Session = Depends(get_db)):
    tasks = db.query(Task).order_by(Task.id.desc()).all()
    TASKS_ACTIVE_GAUGE.set(len(tasks))
    return tasks


@app.post("/tasks", response_model=TaskResponse, status_code=201)
def create_task(payload: TaskCreate, db: Session = Depends(get_db)):
    task = Task(title=payload.title, description=payload.description)
    db.add(task)
    db.commit()
    db.refresh(task)
    TASKS_CREATED_TOTAL.inc()
    TASKS_ACTIVE_GAUGE.set(db.query(Task).count())
    logger.info("Created task id=%s title=%s", task.id, task.title)
    return task


@app.patch("/tasks/{task_id}", response_model=TaskResponse)
def update_task(task_id: int, payload: TaskUpdate, db: Session = Depends(get_db)):
    task = db.get(Task, task_id)
    if not task:
        logger.warning("Task id=%s not found for update", task_id)
        raise HTTPException(status_code=404, detail="Task not found")
    for field, value in payload.model_dump(exclude_unset=True).items():
        setattr(task, field, value)
    db.commit()
    db.refresh(task)
    return task


@app.delete("/tasks/{task_id}", status_code=204)
def delete_task(task_id: int, db: Session = Depends(get_db)):
    task = db.get(Task, task_id)
    if not task:
        raise HTTPException(status_code=404, detail="Task not found")
    db.delete(task)
    db.commit()
    TASKS_ACTIVE_GAUGE.set(db.query(Task).count())
    logger.info("Deleted task id=%s", task_id)
    return Response(status_code=204)


@app.get("/error-demo")
def error_demo():
    logger.error("Simulated 500 error for observability demo")
    raise HTTPException(status_code=500, detail="Simulated internal error")
