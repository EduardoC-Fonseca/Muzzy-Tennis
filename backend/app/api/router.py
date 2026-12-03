from fastapi import APIRouter

from app.api.routes import admin_reservas, auth, health, horarios, quadras, reservas, usuarios

api_router = APIRouter()
api_router.include_router(health.router)
api_router.include_router(auth.router)
api_router.include_router(quadras.router)
api_router.include_router(horarios.router)
api_router.include_router(reservas.router)
api_router.include_router(usuarios.router)
api_router.include_router(admin_reservas.router)

# As avaliações (tarefas 24 e 25) ficam em reservas (POST /reservas/{codigo}/avaliacao) e em
# quadras (GET /quadras/{quadra_id}/avaliacoes).
