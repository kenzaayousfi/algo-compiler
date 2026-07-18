#ifndef AST_H
#define AST_H

typedef struct AST AST;

struct AST {
  char *label;
  AST *left;
  AST *right;
  AST *third;
  AST *next;
};

AST *ast_make_leaf(const char *label);
AST *ast_make_node(const char *label, AST *left, AST *right);
AST *ast_make_node3(const char *label, AST *left, AST *right, AST *third);
AST *ast_append(AST *list, AST *node);

void ast_print_dot(AST *root, const char *filename);
void ast_free(AST *root);

#endif
