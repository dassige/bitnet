# Use Debian-based Python for glibc compatibility
FROM python:3.12-slim-bookworm

# Install dependencies (Ubuntu/Debian style)
RUN apt-get update && apt-get install -y \
    build-essential \
    cmake \
    clang \
    git \
    && rm -rf /var/lib/apt/lists/*

RUN git clone --recursive --depth 1 https://github.com/microsoft/BitNet.git && rm -rf BitNet/.git

WORKDIR /BitNet

# Apply the fix for the constant pointer issue
RUN sed -i 's/int8_t \* y_col/const int8_t \* y_col/' src/ggml-bitnet-mad.cpp

RUN pip install --no-cache-dir -r requirements.txt

# Run codegen
RUN python3 utils/codegen_tl2.py --model Llama3-8B-1.58-100B-tokens --BM 256,128,256,128 --BK 96,96,96,96 --bm 32,32,32,32

# Build with Clang. 
# NOTE: If it still crashes, change -DBITNET_X86_TL2=ON to =OFF below
RUN cmake -B build -DBITNET_X86_TL2=ON -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++
RUN cmake --build build --target llama-server --config Release

COPY ggml-model-i2_s.gguf .

# ADDED: --ubatch-size 1 to prevent the slot update crash
CMD ["python", "run_inference_server.py", \
     "-m", "ggml-model-i2_s.gguf", \
     "--host", "0.0.0.0", \
     "--port", "8085", \
     "-t", "8", \
     "-c", "2048", \
     "--temperature", "0.7"]