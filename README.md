# ALGO Compiler

A compiler written in C using Flex and Bison that translates the ALGO language into SIPRO assembly code.

## Features

- Lexical analysis using Flex
- Syntax analysis using Bison
- Abstract Syntax Tree (AST)
- Semantic analysis
- SIPRO assembly code generation
- Build automation with Makefile

## Technologies

- C
- Flex
- Bison
- Make

## Project Structure

```text
algo-compiler/
├── bin/
│   ├── asipro
│   └── sipro
├── src/
│   ├── ast.c
│   ├── ast.h
│   ├── compil.l
│   ├── compil.y
│   ├── types.c
│   └── types.h
├── Makefile
└── README.pdf
```

## Build

Compile the project:

```bash
make
```

## Usage

The compiler translates programs written in the ALGO language into SIPRO assembly.

> This project requires the SIPRO tools (`asipro` and `sipro`) included in the repository.

## Author

**Kenza Yousfi**
