from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    app_name: str = "tasks-app"
    database_url: str = "postgresql+psycopg://postgres:postgres@localhost:5432/tasks"
    otel_enabled: bool = False
    otel_exporter_otlp_endpoint: str = "http://jaeger:4318/v1/traces"
    log_level: str = "INFO"

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")


settings = Settings()
