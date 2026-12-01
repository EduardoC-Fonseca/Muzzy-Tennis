"""Contratos da avaliação da quadra pelo cliente (tarefas 24 e 25 — HU06, CT19, CT20, CT21)."""

from datetime import date
from typing import Annotated

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, field_validator

from app.models.avaliacao import COMENTARIO_MAX, NOTA_MAX, NOTA_MIN, Avaliacao
from app.schemas.common import DataHora, Pagina


class AvaliacaoCriar(BaseModel):
    """Corpo de POST /reservas/{codigo}/avaliacao."""

    model_config = ConfigDict(extra="forbid")

    nota: int = Field(
        ge=NOTA_MIN, le=NOTA_MAX, strict=True, description="Estrelas, número inteiro de 1 a 5"
    )
    comentario: Annotated[
        str | None,
        StringConstraints(strip_whitespace=True, max_length=COMENTARIO_MAX),
    ] = Field(default=None, description=f"Opcional, até {COMENTARIO_MAX} caracteres (CT21)")

    @field_validator("comentario")
    @classmethod
    def _comentario(cls, v: str | None) -> str | None:
        return v or None  # comentário em branco é o mesmo que nenhum


def nome_do_autor(nome: str) -> str:
    """Primeiro nome e inicial do último sobrenome: "Ana Maria Cliente" vira "Ana C."."""
    partes = nome.split()
    if len(partes) < 2:
        return nome.strip()
    return f"{partes[0]} {partes[-1][0].upper()}."


class AvaliacaoPublica(BaseModel):
    """A avaliação como aparece na página da quadra. Do autor, só o primeiro nome e a inicial
    do sobrenome (ex.: "Ana C."): o e-mail e o nome completo não são publicados."""

    id: int
    nota: int
    comentario: str | None
    autor: str = Field(description='Primeiro nome e inicial do sobrenome, ex.: "Ana C."')
    data_reserva: date = Field(description="Data em que o cliente usou a quadra")
    criado_em: DataHora

    @classmethod
    def de(cls, avaliacao: Avaliacao) -> "AvaliacaoPublica":
        return cls(
            id=avaliacao.id,
            nota=avaliacao.nota,
            comentario=avaliacao.comentario,
            autor=nome_do_autor(avaliacao.cliente.nome),
            data_reserva=avaliacao.reserva.horario.data,
            criado_em=avaliacao.criado_em,
        )


class ResumoAvaliacoes(BaseModel):
    """Nota média e contagem das avaliações de uma quadra (tarefa 25)."""

    nota_media: float | None = Field(
        description="Média das notas, com uma casa decimal; null se a quadra não tem avaliações"
    )
    total_avaliacoes: int
    distribuicao: dict[str, int] = Field(
        description='Quantas avaliações de cada nota, de "1" a "5" (todas as chaves presentes)'
    )


class QuadraAvaliada(ResumoAvaliacoes):
    id: int
    nome: str


class AvaliacaoRealizada(BaseModel):
    """Resposta de POST /reservas/{codigo}/avaliacao: a avaliação publicada e a nota média da
    quadra já atualizada (CT19)."""

    avaliacao: AvaliacaoPublica
    quadra: QuadraAvaliada


class AvaliacoesDaQuadra(ResumoAvaliacoes):
    """Resposta de GET /quadras/{quadra_id}/avaliacoes: o resumo e a página de avaliações, das
    mais recentes para as mais antigas."""

    quadra_id: int
    avaliacoes: Pagina[AvaliacaoPublica]
