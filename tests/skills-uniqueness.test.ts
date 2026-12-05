import { readdirSync, readFileSync, statSync } from "node:fs";
import { basename, dirname, join, relative } from "node:path";
import { describe, expect, it } from "vitest";
import { parse as parseYaml } from "yaml";

// Deux familles d'arborescences, deux contrats différents :
//
//   common/ + supervision/  -> external_dirs Hermes, chargées à l'exécution.
//     Le chargeur construit son index sur `name` = dossier et tronque la
//     description à 60 caractères (au-delà, le déclenchement se dégrade).
//
//   skills/                 -> marketplace plugin (Claude Code), descriptions
//     longues assumées, `_template` porte volontairement un autre `name`.
//
// Ce qui vaut pour toutes : un nom de skill ne peut exister qu'une fois. Un
// doublon entre deux arborescences signifie qu'une seule est lue, et que la
// correction faite dans l'autre n'arrive jamais (constaté en production :
// gitea-stale-lock-recovery, version corrigée dans common/ jamais chargée).
// vendor/ est exclu : c'est une copie amont assumée, pas une skill servie.
const HERMES_TREES = ["common", "supervision"];
const ALL_TREES = [...HERMES_TREES, "skills"];

interface SkillFile {
  tree: string;
  name: string;
  file: string;
  frontmatter: Record<string, unknown>;
}

function walk(dir: string, acc: string[] = []): string[] {
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    if (entry.name.startsWith(".")) continue;
    const path = join(dir, entry.name);
    if (entry.isDirectory()) walk(path, acc);
    else if (entry.name === "SKILL.md") acc.push(path);
  }
  return acc;
}

function frontmatterOf(file: string): Record<string, unknown> {
  const text = readFileSync(file, "utf8");
  const match = text.match(/^---\r?\n([\s\S]*?)\r?\n---/);
  if (!match) throw new Error(`${file}: pas de frontmatter YAML`);
  return (parseYaml(match[1]) ?? {}) as Record<string, unknown>;
}

const skills: SkillFile[] = ALL_TREES.flatMap((tree) => {
  if (!statSync(tree, { throwIfNoEntry: false })?.isDirectory()) return [];
  return walk(tree).map((file) => ({
    tree,
    name: basename(dirname(file)),
    file: relative(process.cwd(), file),
    frontmatter: frontmatterOf(file),
  }));
});

const hermesSkills = skills.filter((skill) =>
  HERMES_TREES.includes(skill.tree),
);

describe("Skills du dépôt", () => {
  it("trouve des skills à contrôler", () => {
    expect(skills.length).toBeGreaterThan(30);
  });

  it("n'a aucun nom de skill en double entre les arborescences servies", () => {
    const byName = new Map<string, string[]>();
    for (const skill of skills) {
      byName.set(skill.name, [...(byName.get(skill.name) ?? []), skill.file]);
    }
    const collisions = [...byName.entries()].filter(
      ([, files]) => files.length > 1,
    );
    expect(
      collisions.map(([name, files]) => `${name}: ${files.join(" + ")}`),
    ).toEqual([]);
  });

  it("a, pour les skills Hermes, un name égal au nom du dossier", () => {
    const mismatches = hermesSkills
      .filter((skill) => skill.frontmatter.name !== skill.name)
      .map((skill) => `${skill.file}: name=${String(skill.frontmatter.name)}`);
    expect(mismatches).toEqual([]);
  });

  it("a, pour les skills Hermes, une description de 60 caractères au plus", () => {
    const bad = hermesSkills.flatMap((skill) => {
      const description = skill.frontmatter.description;
      if (typeof description !== "string" || description.length === 0) {
        return [`${skill.file}: description absente`];
      }
      return description.length > 60
        ? [`${skill.file}: ${description.length} caractères`]
        : [];
    });
    expect(bad).toEqual([]);
  });

  it("donne un name et une description exploitables à toutes les skills", () => {
    const bad = skills.flatMap((skill) => {
      const { name, description } = skill.frontmatter;
      const problems: string[] = [];
      if (typeof name !== "string" || name.trim() === "")
        problems.push("name vide");
      if (typeof description !== "string" || description.trim() === "")
        problems.push("description vide");
      return problems.map((problem) => `${skill.file}: ${problem}`);
    });
    expect(bad).toEqual([]);
  });
});
