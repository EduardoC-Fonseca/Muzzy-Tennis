import re
from typing import Annotated

from pydantic import AfterValidator, BaseModel, ConfigDict, Field, field_validator

from app.models.enums import PapelUsuario
from app.schemas.common import DataHora


class UsuarioPublico(BaseModel):
    """Dados do usuário expostos pela API (nunca inclui senha_hash)."""

    model_config = ConfigDict(from_attributes=True)

    id: int
    nome: str
    email: str  # já validado na entrada; saída não revalida
    telefone: str | None
    papel: PapelUsuario
    status: bool  # True = ativo
    criado_em: DataHora


class UsuarioAdmin(UsuarioPublico):
    """Usuário visto pelo administrador (tarefas 19 e 21): inclui quando foi desativado."""

    data_desativacao: DataHora | None


class UsuarioStatusAlterado(UsuarioAdmin):
    """Resposta de PATCH /usuarios/{id}/status: o usuário e quantas reservas a desativação
    cancelou (tarefa 21)."""

    reservas_canceladas: int


class UsuarioStatusAlterar(BaseModel):
    """Corpo de PATCH /usuarios/{id}/status (tarefa 21)."""

    model_config = ConfigDict(extra="forbid")

    status: bool = Field(description="false desativa a conta; true a reativa")


SENHA_MIN = 8
SENHA_MAX = 128
_EMAIL = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")


# Letras de qualquer idioma (com acentos), espaço, apóstrofo, hífen e ponto.
# Ex.: "Maria José", "D'Ávila", "João-Pedro", "Ana M. Souza".
_NOME_PERMITIDO = re.compile(r"^[^\W\d_]+(?:[ '’.\-]+[^\W\d_]*)*$")


def _nome(v: str) -> str:
    v = " ".join(v.split())
    if not v:
        raise ValueError("Informe o nome.")
    if not _NOME_PERMITIDO.match(v):
        raise ValueError("Use apenas letras, espaços, apóstrofo, hífen e ponto.")
    if sum(c.isalpha() for c in v) < 2:
        raise ValueError("O nome deve ter pelo menos 2 letras.")
    return v


def _email(v: str) -> str:
    v = v.strip().lower()
    if not _EMAIL.match(v):
        raise ValueError("E-mail inválido.")
    return v


def _telefone(v: str | None) -> str | None:
    v = (v or "").strip()
    if not v:
        return None
    digitos = re.sub(r"\D", "", v)
    if not re.fullmatch(r"[\d\s()+\-]+", v) or not 10 <= len(digitos) <= 13:
        raise ValueError("Telefone inválido. Informe DDD e número, ex.: (31) 99999-9999.")
    return v


# Dados de identificação, comuns ao cadastro de dono e à reserva do cliente.
Nome = Annotated[str, Field(min_length=1, max_length=150), AfterValidator(_nome)]
Email = Annotated[str, Field(max_length=150), AfterValidator(_email)]
Telefone = Annotated[str | None, Field(max_length=20), AfterValidator(_telefone)]


class DonoRegistrar(BaseModel):
    """Corpo de POST /auth/registro: cadastro público de dono de quadra (P03).

    A confirmação de senha é responsabilidade da tela; a API recebe a senha uma vez.
    """

    model_config = ConfigDict(extra="forbid")

    nome: Nome
    email: Email
    telefone: Telefone = None
    senha: str = Field(min_length=SENHA_MIN, max_length=SENHA_MAX)

    @field_validator("senha")
    @classmethod
    def _senha(cls, v: str) -> str:
        if not v.strip():
            raise ValueError("A senha não pode conter apenas espaços.")
        return v
