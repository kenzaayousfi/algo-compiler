SHELL=/bin/sh

LEX=flex
YACC=bison
CC=gcc

SRC_DIR=src
BIN_DIR=bin
BUILD_DIR=build

PROG=compil
TARGET=$(BIN_DIR)/$(PROG)

CFLAGS=-g -std=c2x -pedantic -Wall -Werror -Wwrite-strings
CPPFLAGS=-I$(SRC_DIR) -I$(BUILD_DIR)
LDFLAGS=
LEXOPTS=-D_POSIX_SOURCE -DYY_NO_INPUT --nounput
YACCOPTS=

OBJS=$(BUILD_DIR)/lex.yy.o \
     $(BUILD_DIR)/$(PROG).tab.o \
     $(BUILD_DIR)/types.o \
     $(BUILD_DIR)/ast.o

.PHONY: all clean directories

all: directories $(TARGET)

directories:
	mkdir -p $(BUILD_DIR) $(BIN_DIR)
	chmod +x $(BIN_DIR)/asipro $(BIN_DIR)/sipro

$(TARGET): $(OBJS)
	$(CC) $(OBJS) -o $@ $(LDFLAGS)

$(BUILD_DIR)/lex.yy.c: $(SRC_DIR)/$(PROG).l $(BUILD_DIR)/$(PROG).tab.h
	$(LEX) $(LEXOPTS) -o $@ $<

$(BUILD_DIR)/lex.yy.h: $(SRC_DIR)/$(PROG).l | directories
	$(LEX) $(LEXOPTS) --header-file=$@ -o $(BUILD_DIR)/lex.tmp.c $<
	rm -f $(BUILD_DIR)/lex.tmp.c

$(BUILD_DIR)/$(PROG).tab.c $(BUILD_DIR)/$(PROG).tab.h: \
	$(SRC_DIR)/$(PROG).y $(BUILD_DIR)/lex.yy.h | directories
	$(YACC) $(YACCOPTS) $(SRC_DIR)/$(PROG).y \
		-d -v \
		--defines=$(BUILD_DIR)/$(PROG).tab.h \
		--output=$(BUILD_DIR)/$(PROG).tab.c \
		--graph=$(BUILD_DIR)/$(PROG).gv

$(BUILD_DIR)/lex.yy.o: $(BUILD_DIR)/lex.yy.c
	$(CC) $(CPPFLAGS) $(CFLAGS) -c $< -o $@

$(BUILD_DIR)/$(PROG).tab.o: \
	$(BUILD_DIR)/$(PROG).tab.c \
	$(SRC_DIR)/types.h \
	$(SRC_DIR)/ast.h
	$(CC) $(CPPFLAGS) $(CFLAGS) -c $< -o $@

$(BUILD_DIR)/types.o: $(SRC_DIR)/types.c $(SRC_DIR)/types.h
	$(CC) $(CPPFLAGS) $(CFLAGS) -c $< -o $@

$(BUILD_DIR)/ast.o: $(SRC_DIR)/ast.c $(SRC_DIR)/ast.h
	$(CC) $(CPPFLAGS) $(CFLAGS) -c $< -o $@

clean:
	rm -rf $(BUILD_DIR)
	rm -f $(TARGET)
