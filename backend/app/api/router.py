from fastapi import APIRouter

from app.api.routes import auth, health, horarios, quadras, reservas, usuarios

api_router = APIRouter()
api_router.include_router(health.router)
api_router.include_router(auth.router)
api_router.include_router(quadras.router)
api_router.include_router(horarios.router)
api_router.include_router(reservas.router)
api_router.include_router(usuarios.router)

# Próximos módulos da EAP (docs/gerenciamento/cronograma.md):
#   usuarios/admin: desativação e reativação (21, 55) · avaliacoes (24, 25)
