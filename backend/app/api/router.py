from fastapi import APIRouter

from app.api.routes import auth, health, horarios, quadras, reservas

api_router = APIRouter()
api_router.include_router(health.router)
api_router.include_router(auth.router)
api_router.include_router(quadras.router)
api_router.include_router(horarios.router)
api_router.include_router(reservas.router)

# Próximos módulos da EAP (docs/gerenciamento/cronograma.md):
#   reservas: pagamento (15, 53), cancelamento (16), consulta (18, 49)
#   estornos (54) · usuarios/admin (19, 21, 55) · avaliacoes (24, 25)
