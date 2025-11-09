
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, EmailStr
from sqlalchemy import create_engine, Column, Integer, String, Text, DateTime
from sqlalchemy.ext.declarative import declarative_base
from sqlalchemy.orm import sessionmaker
from datetime import datetime
import logging
import os

# Setup minimal logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

app = FastAPI()

# Database setup
DATABASE_URL = os.getenv(
    "DATABASE_URL",
    "postgresql://postgres:Admin%40011235@35.232.108.201:5432/website?sslmode=require"
)
engine = create_engine(DATABASE_URL)
SessionLocal = sessionmaker(bind=engine)
Base = declarative_base()

# Database Model
class FormSubmission(Base):
    __tablename__ = "form_submissions"
    
    id = Column(Integer, primary_key=True)
    form_type = Column(String(50), nullable=False)
    first_name = Column(String(100))
    last_name = Column(String(100))
    email = Column(String(255))
    phone = Column(String(20))
    company = Column(String(255))
    job_title = Column(String(255))
    message = Column(Text)
    created_at = Column(DateTime, default=datetime.utcnow)

# Pydantic Models
class LeadData(BaseModel):
    first_name: str
    last_name: str
    company: str
    job_title: str
    email: EmailStr
    phone: str
    primary_challenge: str

class ToolCallRequest(BaseModel):
    call: dict
    name: str
    args: LeadData

@app.post("/handleToolCall")
async def handle_tool_call(request: ToolCallRequest):
    """Save lead to database"""
    
    # Only log essential info - NO TRANSCRIPT
    logger.info(f"Saving lead: {request.args.first_name} {request.args.last_name} from {request.args.company}")
    
    db = SessionLocal()
    
    try:
        call_id = request.call.get('call_id', 'unknown')
        
        # Direct database insert
        new_submission = FormSubmission(
            form_type='demo_request_zai',
            first_name=request.args.first_name,
            last_name=request.args.last_name,
            email=request.args.email,
            phone=request.args.phone,
            company=request.args.company,
            job_title=request.args.job_title,
            message=f"[Call ID: {call_id}]\n\nChallenge: {request.args.primary_challenge}",
            created_at=datetime.utcnow()
        )
        
        db.add(new_submission)
        db.commit()
        db.refresh(new_submission)
        
        logger.info(f"✅ Saved (ID: {new_submission.id})")
        
        return {
            "response": f"Perfect! I've got all your details, {request.args.first_name}. Our demo team will reach out to {request.args.email} within 24 hours to schedule your personalized demo. Looking forward to showing you what Zlavox AI Agents can do for {request.args.company}!",
            "success": True
        }
        
    except Exception as e:
        db.rollback()
        logger.error(f"❌ Error: {str(e)}")
        raise HTTPException(status_code=500, detail="Failed to save lead")
    finally:
        db.close()

@app.get("/health")
async def health_check():
    return {"status": "healthy"}

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8080)
