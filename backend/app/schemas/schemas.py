from datetime import date, datetime
from pydantic import BaseModel, EmailStr, Field, model_validator

# Backend columns are numeric(20,2); keep a friendly upper bound so absurd
# values fail validation instead of hitting a database overflow error.
MAX_AMOUNT = 1_000_000_000_000_000  # 1 kuadriliun

# ---- Auth ----
class RegisterIn(BaseModel):
    email: EmailStr
    password: str = Field(min_length=6, max_length=128)
    name: str | None = None

class LoginIn(BaseModel):
    email: EmailStr
    password: str

class TokenOut(BaseModel):
    access_token: str
    token_type: str = "bearer"

class ResetPasswordIn(BaseModel):
    email: EmailStr

# ---- User ----
class ProfileOut(BaseModel):
    id: str
    email: str
    name: str | None
    is_premium: bool = False
    created_at: datetime | None

class ProfileUpdate(BaseModel):
    name: str | None = None
    email: EmailStr | None = None

# ---- Categories ----
class CategoryIn(BaseModel):
    name: str = Field(min_length=1, max_length=64)

class CategoryOut(BaseModel):
    id: str
    user_id: str | None
    name: str
    is_default: bool

# ---- Transactions ----
class TxnIn(BaseModel):
    type: str = Field(pattern="^(income|expense)$")
    amount: float = Field(gt=0, le=MAX_AMOUNT)
    category_id: str | None = None
    date: date
    merchant: str | None = None
    note: str | None = None
    source: str = "Manual"

class TxnOut(TxnIn):
    id: str
    user_id: str
    created_at: datetime | None
    category_name: str | None = None

# ---- Budgets ----
class BudgetIn(BaseModel):
    category_id: str | None = None
    amount: float = Field(gt=0, le=MAX_AMOUNT)
    period: str = Field(default="monthly", pattern="^(monthly|weekly)$")
    start_date: date
    end_date: date
    budget_type: str = Field(default="expense", pattern="^(expense|savings)$")
    title: str | None = None
    saved_amount: float = Field(default=0.0, ge=0, le=MAX_AMOUNT)

    @model_validator(mode="after")
    def _validate_kind(self):
        if self.budget_type == "expense":
            if not self.category_id:
                raise ValueError(
                    "Kategori wajib dipilih untuk budget pengeluaran.")
            # Savings-only field is meaningless for expense budgets.
            self.saved_amount = 0.0
        else:
            self.saved_amount = max(0.0, self.saved_amount or 0.0)
            if not (self.title or "").strip():
                self.title = "Tabungan"
        return self

class BudgetOut(BudgetIn):
    id: str
    user_id: str
    spent: float = 0.0
    pct: float = 0.0
    category_name: str | None = None

# ---- AI / Insights ----
class ChatIn(BaseModel):
    question: str = Field(min_length=1, max_length=2000)

class ChatOut(BaseModel):
    answer: str

class VoiceParseIn(BaseModel):
    text: str = Field(min_length=1, max_length=1000)

class VoiceParseOut(BaseModel):
    amount: float
    merchant: str
    category: str

class InsightOut(BaseModel):
    id: str
    type: str
    message: str
    created_at: datetime | None
    is_read: bool

# ---- Dashboard ----
class SummaryOut(BaseModel):
    total_income: float
    total_expense: float
    balance: float
    savings: float

class BreakdownItem(BaseModel):
    category_id: str | None
    category_name: str
    total: float

# ---- Payments (Midtrans Snap) ----
class PaymentRequest(BaseModel):
    amount: float = Field(gt=0)
    plan_name: str = Field(min_length=1, max_length=100)

class PaymentResponse(BaseModel):
    order_id: str
    token: str
    redirect_url: str
