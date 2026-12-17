from pydantic import BaseModel, Field, HttpUrl
from typing import Literal

class ProjectCreate(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    market: Literal['USA', 'UK', 'Both'] = 'USA'
    product_type: Literal['ebook', 'printable', 'planner', 'workbook', 'bundle'] = 'printable'
    audience: str = Field(default='', max_length=300)
    custom_instructions: str = Field(default='', max_length=10000)

class EvidenceCreate(BaseModel):
    source_url: HttpUrl
    source_title: str = Field(default='', max_length=200)
    notes: str = Field(default='', max_length=3000)
    demand_signal: str = Field(default='', max_length=500)
    competition_signal: str = Field(default='', max_length=500)

class BriefCreate(BaseModel):
    problem: str = Field(min_length=10, max_length=1500)
    buyer: str = Field(min_length=3, max_length=1000)
    differentiation: str = Field(min_length=10, max_length=1500)
    price_hypothesis: str = Field(default='', max_length=100)
    custom_instructions: str = Field(default='', max_length=10000)

class ApprovalRequest(BaseModel):
    approved: bool
