#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "ast.h"

static char *ast_strdup(const char *s) {
  char *p = malloc(strlen(s) + 1);
  if (p == NULL) {
    fprintf(stderr, "Erreur memoire AST\n");
    exit(EXIT_FAILURE);
  }
  strcpy(p, s);
  return p;
}

AST *ast_make_leaf(const char *label) {
  AST *n = malloc(sizeof(AST));
  if (n == NULL) {
    fprintf(stderr, "Erreur memoire AST\n");
    exit(EXIT_FAILURE);
  }
  n->label = ast_strdup(label);
  n->left = NULL;
  n->right = NULL;
  n->third = NULL;
  n->next = NULL;
  return n;
}

AST *ast_make_node(const char *label, AST *left, AST *right) {
  AST *n = ast_make_leaf(label);
  n->left = left;
  n->right = right;
  return n;
}

AST *ast_make_node3(const char *label, AST *left, AST *right, AST *third) {
  AST *n = ast_make_leaf(label);
  n->left = left;
  n->right = right;
  n->third = third;
  return n;
}

AST *ast_append(AST *list, AST *node) {
  AST *p;
  if (list == NULL) {
    return node;
  }
  p = list;
  while (p->next != NULL) {
    p = p->next;
  }
  p->next = node;
  return list;
}

static int ast_emit_dot_node(FILE *f, AST *node, int *id) {
  int my_id;
  int child_id;
  if (node == NULL) {
    return -1;
  }
  my_id = (*id)++;
  fprintf(f, "  n%d [label=\"%s\"];\n", my_id, node->label);
  if (node->left != NULL) {
    child_id = ast_emit_dot_node(f, node->left, id);
    fprintf(f, "  n%d -> n%d [label=\"L\"];\n", my_id, child_id);
  }
  if (node->right != NULL) {
    child_id = ast_emit_dot_node(f, node->right, id);
    fprintf(f, "  n%d -> n%d [label=\"R\"];\n", my_id, child_id);
  }
  if (node->third != NULL) {
    child_id = ast_emit_dot_node(f, node->third, id);
    fprintf(f, "  n%d -> n%d [label=\"cond\"];\n", my_id, child_id);
  }
  if (node->next != NULL) {
    child_id = ast_emit_dot_node(f, node->next, id);
    fprintf(f, "  n%d -> n%d [style=dashed,label=\"next\"];\n", my_id,
        child_id);
  }
  return my_id;
}

void ast_print_dot(AST *root, const char *filename) {
  FILE *f;
  int id = 0;
  f = fopen(filename, "w");
  if (f == NULL) {
    fprintf(stderr, "Impossible d'ouvrir %s\n", filename);
    exit(EXIT_FAILURE);
  }
  fprintf(f, "digraph AST {\n");
  fprintf(f, "  rankdir=TB;\n");
  fprintf(f, "  node [shape=box, style=filled, fillcolor=lightblue];\n");
  if (root != NULL) {
    ast_emit_dot_node(f, root, &id);
  }
  fprintf(f, "}\n");
  fclose(f);
}

void ast_free(AST *root) {
  if (root == NULL) {
    return;
  }
  ast_free(root->left);
  ast_free(root->right);
  ast_free(root->third);
  ast_free(root->next);
  free(root->label);
  free(root);
}
