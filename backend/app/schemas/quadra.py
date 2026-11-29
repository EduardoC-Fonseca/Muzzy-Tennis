import re
from decimal import Decimal

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from app.models.enums import TipoPiso
from app.models.quadra import DESCRICAO_MAX
from app.schemas.common import DataHoraUTC, Dinheiro

# fmt: off
UFS = frozenset({
    "AC", "AL", "AP", "AM", "BA", "CE", "DF", "ES", "GO", "MA", "MT", "MS", "MG", "PA",
    "PB", "PR", "PE", "PI", "RJ", "RN", "RS", "RO", "RR", "SC", "SP", "SE", "TO",
})
# fmt: on
_CEP = re.compile(r"^\d{5}-?\d{3}$")


class _ValidacoesQuadra(BaseModel):
    """Normalizações comuns ao cadastro e à edição. Só rodam nos campos enviados."""

    model_config = ConfigDict(str_strip_whitespace=True, extra="forbid")

    @field_validator("numero", check_fields=False)
    @classmethod
    def _numero_vazio_vira_nulo(cls, v: str | None) -> str | None:
        return v or None

    @field_validator("estado", check_fields=False)
    @classmethod
    def _validar_uf(cls, v: str) -> str:
        uf = v.upper()
        if uf not in UFS:
            raise ValueError("UF inválida. Use a sigla do estado, ex.: MG.")
        return uf

    @field_validator("cep", check_fields=False)
    @classmethod
    def _normalizar_cep(cls, v: str) -> str:
        if not _CEP.match(v):
            raise ValueError("CEP inválido. Use o formato 00000-000.")
        digitos = v.replace("-", "")
        return f"{digitos[:5]}-{digitos[5:]}"


class QuadraCriar(_ValidacoesQuadra):
    """Corpo de POST /quadras (tarefa 12 / HU03 / CT07, CT08, CT10)."""

    nome: str = Field(min_length=1, max_length=150)
    descricao: str = Field(min_length=1, max_length=DESCRICAO_MAX)
    tipo_piso: TipoPiso
    coberta: bool = False
    limite_jogadores: int = Field(gt=0)
    preco_hora: Decimal = Field(gt=0, max_digits=10, decimal_places=2)
    endereco: str = Field(min_length=1, max_length=255)
    numero: str | None = Field(default=None, max_length=20)
    bairro: str = Field(min_length=1, max_length=100)
    cidade: str = Field(min_length=1, max_length=100)
    estado: str = Field(min_length=2, max_length=2)
    cep: str


class QuadraAtualizar(_ValidacoesQuadra):
    """Corpo de PATCH /quadras/{id} (tarefa 68). Envie só o que muda; as regras de cada campo
    são as do cadastro. ``numero: null`` apaga o número; nos demais campos, ``null`` é
    rejeitado. ``ativa: false`` tira a quadra da busca pública sem apagá-la."""

    # Sem "| None": omitir mantém o valor; enviar null é rejeitado como valor inválido.
    nome: str = Field(default=None, min_length=1, max_length=150)  # type: ignore[assignment]
    descricao: str = Field(default=None, min_length=1, max_length=DESCRICAO_MAX)  # type: ignore[assignment]
    tipo_piso: TipoPiso = None  # type: ignore[assignment]
    coberta: bool = None  # type: ignore[assignment]
    limite_jogadores: int = Field(default=None, gt=0)  # type: ignore[assignment]
    preco_hora: Decimal = Field(default=None, gt=0, max_digits=10, decimal_places=2)  # type: ignore[assignment]
    endereco: str = Field(default=None, min_length=1, max_length=255)  # type: ignore[assignment]
    numero: str | None = Field(default=None, max_length=20)
    bairro: str = Field(default=None, min_length=1, max_length=100)  # type: ignore[assignment]
    cidade: str = Field(default=None, min_length=1, max_length=100)  # type: ignore[assignment]
    estado: str = Field(default=None, min_length=2, max_length=2)  # type: ignore[assignment]
    cep: str = None  # type: ignore[assignment]
    ativa: bool = None  # type: ignore[assignment]

    @model_validator(mode="after")
    def _algum_campo(self) -> "QuadraAtualizar":
        if not self.model_fields_set:
            raise ValueError("Informe ao menos um campo para alterar.")
        return self


class FotoQuadraPublica(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    url: str
    nome_arquivo: str | None
    tipo_arquivo: str | None
    tamanho_bytes: int | None
    principal: bool
    ordem: int


class QuadraPublica(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    dono_id: int
    nome: str
    descricao: str
    tipo_piso: TipoPiso
    coberta: bool
    limite_jogadores: int
    preco_hora: Dinheiro
    endereco: str
    numero: str | None
    bairro: str
    cidade: str
    estado: str
    cep: str
    ativa: bool
    fotos: list[FotoQuadraPublica]
    criado_em: DataHoraUTC
    atualizado_em: DataHoraUTC


class QuadraResumo(BaseModel):
    """Item das listagens (cards de resultado da busca)."""

    model_config = ConfigDict(from_attributes=True)

    id: int
    nome: str
    tipo_piso: TipoPiso
    coberta: bool
    limite_jogadores: int
    preco_hora: Dinheiro
    bairro: str
    cidade: str
    estado: str
    ativa: bool
    foto_principal: str | None = Field(validation_alias="foto_principal_url")


class FotoRejeitada(BaseModel):
    nome_arquivo: str
    code: str
    motivo: str


class UploadFotosResposta(BaseModel):
    fotos: list[FotoQuadraPublica]
    rejeitadas: list[FotoRejeitada]
