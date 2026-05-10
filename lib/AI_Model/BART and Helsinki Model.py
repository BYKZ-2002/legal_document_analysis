import os
import fitz  # PyMuPDF
import pytesseract
from PIL import Image
import io
from flask import Flask, request, jsonify
from flask_cors import CORS 
from transformers import BartForConditionalGeneration, BartTokenizer, MarianMTModel, MarianTokenizer
import textwrap

# Initialize Flask and CORS
app = Flask(__name__)
CORS(app)

# Load the BART summarization model
summarization_model_name = "facebook/bart-large-cnn"
summarization_model = BartForConditionalGeneration.from_pretrained(summarization_model_name)
summarization_tokenizer = BartTokenizer.from_pretrained(summarization_model_name)

# Load the Helsinki translation model
translation_model_name = "Helsinki-NLP/opus-mt-en-zh"
translation_model = MarianMTModel.from_pretrained(translation_model_name)
translation_tokenizer = MarianTokenizer.from_pretrained(translation_model_name)

# Function to extract text from PDF using PyMuPDF (for text-based PDFs)
def extract_text_from_pdf(pdf_path):
    doc = fitz.open(pdf_path)
    text = ""
    for page_num in range(doc.page_count):
        page = doc[page_num]
        # Check if the page has text content or is an image-based page
        text_page = page.get_text("text").strip()
        if text_page:
            text += text_page  # Add text from text-based page
        else:
            # If no text is found, consider it as an image-based page and apply OCR
            text += extract_text_from_image(page)
    doc.close()
    return text

# Function to extract text from image-based PDF pages using OCR
def extract_text_from_image(page):
    # Convert PDF page to a PNG image
    pix = page.get_pixmap()
    img = Image.open(io.BytesIO(pix.tobytes()))

    # Use pytesseract to perform OCR on the image
    ocr_text = pytesseract.image_to_string(img)
    return ocr_text

# Function to summarize extracted text using BART model
def text_summarizer(text):
    inputs = summarization_tokenizer.encode("summarize: " + text, return_tensors="pt", max_length=1024, truncation=True)
    summary_ids = summarization_model.generate(inputs, max_length=150, min_length=50, length_penalty=2.0, num_beams=4, early_stopping=True)

    summary = summarization_tokenizer.decode(summary_ids[0], skip_special_tokens=True)
    formatted_summary = "\n".join(textwrap.wrap(summary, width=80))
    return formatted_summary

# Function to translate English text to Chinese using Helsinki-NLP model
def translate_text(text, source_lang="en", target_lang="zh"):
    # Tokenize the input text for the translation model
    translated_inputs = translation_tokenizer.encode(text, return_tensors="pt")

    # Generate the translation
    translated_ids = translation_model.generate(translated_inputs, max_length=512, num_beams=4, early_stopping=True)
    
    # Decode and return the translated text
    translated_text = translation_tokenizer.decode(translated_ids[0], skip_special_tokens=True)
    return translated_text

# API endpoint to handle PDF summarization
@app.route('/summarize_pdf', methods=['POST'])
def summarize_pdf():
    pdf_file = request.files['file']
    if pdf_file:
        # Create a directory 'uploads' if it doesn't exist
        save_directory = os.path.join(os.getcwd(), 'uploads')
        if not os.path.exists(save_directory):
            os.makedirs(save_directory)

        # Save the file to the 'uploads' directory
        pdf_path = os.path.join(save_directory, pdf_file.filename)
        pdf_file.save(pdf_path)
        print(f"Received file: {pdf_file.filename} and saved to {pdf_path}")

        # Extract and summarize text
        extracted_text = extract_text_from_pdf(pdf_path)
        summary = text_summarizer(extracted_text)

        return jsonify({"summary": summary})
    else:
        return jsonify({"error": "No file provided"}), 400

# API endpoint to handle text translation
@app.route('/translate_text', methods=['POST'])
def translate_text_endpoint():
    # Get the JSON request data
    data = request.json
    if not data or 'text' not in data:
        return jsonify({"error": "No text provided"}), 400

    text = data['text']
    print(f"Text to translate: {text}")

    # Perform translation
    translated_text = translate_text(text)
    print(f"Translated Text: {translated_text}")

    return jsonify({"translated_text": translated_text})

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000, debug=True)
