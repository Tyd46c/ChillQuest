# -*- coding: utf-8 -*-
"""Tests de outils/builds_icyveins.py, sans réseau : des données de talents inventées, au format d'Icy Veins."""
import importlib.util
import os
import unittest

from lupa.lua51 import LuaRuntime

ICI = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("builds_icyveins", os.path.join(ICI, "..", "outils", "builds_icyveins.py"))
outil = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(outil)


def talent(nom, noeud, lien, sort, rang_max, points=0, requis=None):
    t = {"name": nom, "nodeId": noeud, "urlId": lien, "requiredPoints": points, "maxRank": rang_max,
         "ranks": [{"id": sort}] * rang_max}
    if requis:
        t["requiredTalent"] = requis
    return t


def donnees(gamma="Gamma", lien_gamma="a"):
    """Branche A : Alpha (2 rangs), Beta (demande 2 points dans A et Alpha 2/2) ; branche B : Gamma (3 rangs)."""
    return {"class": "Mage", "talentGroups": [
        {"name": "A", "talents": [talent("Alpha", 1, "0", 100, 2), None,
                                  talent("Beta", 2, "1", 200, 1, points=2, requis={"index": 0, "rank": 2, "name": "Alpha"})]},
        {"name": "B", "talents": [talent(gamma, 3, lien_gamma, 300, 3)]},
        {"name": "C", "talents": []},
    ]}


ANCIEN = donnees(gamma="Old Gamma", lien_gamma="a")
ACTUEL = donnees(gamma="Gamma", lien_gamma="b")      # renommé, et autre caractère dans les liens récents


def build(code):
    return {"classe": "MAGE", "cle": "iv-test", "fr": "Givre", "en": "Frost", "guide": "frost-mage",
            "auteur": "Auteur", "date": "17/11/2026", "code": code, "version": "1-a"}


class OutilBuildsIcyVeins(unittest.TestCase):
    def setUp(self):
        self.points_avant, outil.POINTS = outil.POINTS, 6

    def tearDown(self):
        outil.POINTS = self.points_avant

    def test_lire_source(self):
        texte = ("# commentaire\n\nMAGE | iv-frost | Givre | Frost | frost-mage | Teloril | 17/11/2026 | "
                 "CCBB~70888-0650090c\n")
        b, = outil.lire_source(texte)
        self.assertEqual((b["classe"], b["cle"], b["code"], b["version"]), ("MAGE", "iv-frost", "CCBB", "70888-0650090c"))

    def test_lire_source_refuse_les_erreurs(self):
        ligne = "MAGE | iv-frost | Givre | Frost | %s | Teloril | 17/11/2026 | CC~1-a"
        with self.assertRaises(outil.Erreur):
            outil.lire_source(ligne % "frost-warrior")                  # guide d'une autre classe
        with self.assertRaises(outil.Erreur):
            outil.lire_source((ligne % "frost-mage") + "\n" + (ligne % "fire-mage"))   # même clé deux fois
        with self.assertRaises(outil.Erreur):
            outil.lire_source("MAGE | iv-frost | Givre")                 # champs manquants

    def test_decoder_dans_l_ordre_avec_les_noms_du_dernier_patch(self):
        points = outil.decoder(build("00a1aa"), ANCIEN, ACTUEL)
        self.assertEqual([t["name"] for t in points], ["Alpha", "Alpha", "Gamma", "Beta", "Gamma", "Gamma"])
        self.assertEqual(outil.verifier(build("00a1aa"), points), [3, 3, 0])
        lignes = [(e["sort"], e["rang"], e["de"], e["a"]) for e in outil.lignes(points)]
        self.assertEqual(lignes, [(100, 2, 10, 11), (300, 1, 12, 12), (200, 1, 13, 13), (300, 3, 14, 15)])

    def test_caractere_inconnu(self):
        with self.assertRaises(outil.Erreur):
            outil.decoder(build("00b1aa"), ANCIEN, ACTUEL)              # "b" n'existe que dans la version récente

    def test_conditions_de_l_arbre(self):
        for code in ("01aaa0",      # Beta avant d'avoir 2 points dans la branche A
                     "000aaa",      # Alpha au-delà de 2/2
                     "00a1a"):      # 5 points au lieu de 6
            with self.subTest(code=code), self.assertRaises(outil.Erreur):
                outil.verifier(build(code), outil.decoder(build(code), ANCIEN, ACTUEL))

    def test_le_bloc_genere_est_du_lua_valide(self):
        b = build("00a1aa")
        etapes = {("iv-test", "MAGE"): outil.lignes(outil.decoder(b, ANCIEN, ACTUEL))}
        bloc = outil.bloc_lua([b], etapes, "2-b")
        self.assertIn("Givre - Icy Veins (Auteur)", bloc)
        self.assertIn("https://www.icy-veins.com/wow-forever/frost-mage-leveling", bloc)
        lua = LuaRuntime()
        lua.execute("B = {} function Build(c, k, fr, en, s) B[#B + 1] = { c = c, k = k, n = #s, last = s[#s] } end")
        lua.execute(bloc)
        self.assertEqual((lua.eval("B[1].c"), lua.eval("B[1].k"), lua.eval("B[1].n")), ("MAGE", "iv-test", 4))
        self.assertEqual((lua.eval("B[1].last[1]"), lua.eval("B[1].last[2]")), (300, 3))

    def test_table_des_liens_en_lua(self):
        """La table de lecture des liens : chaque caractère -> { sort, rang max }, pour les 9 classes."""
        bloc = outil.bloc_lua([], {}, "2-b", {c: ACTUEL for c in outil.CLASSES})
        lua = LuaRuntime()
        lua.execute("L = {} function IcyVeinsLinks(c, t) L[c] = t end")
        lua.execute(bloc)
        self.assertEqual((lua.eval('L.MAGE["0"][1]'), lua.eval('L.MAGE["0"][2]'), lua.eval('L.MAGE["0"][3]')), (100, 2, 1))
        self.assertEqual((lua.eval('L.DRUID["b"][1]'), lua.eval('L.DRUID["b"][3]')), (300, 2))   # caractère du dernier patch, branche 2
        self.assertIsNone(lua.eval('L.MAGE["a"]'))

    def test_remplacer_bloc_garde_le_reste(self):
        bloc1 = outil.DEBUT + "\nA\n" + outil.FIN
        bloc2 = outil.DEBUT + "\nB\n" + outil.FIN
        fichier = outil.remplacer_bloc("-- en-tete\nBuild(1)\n", bloc1)
        self.assertEqual(fichier, "-- en-tete\nBuild(1)\n\n" + bloc1 + "\n")
        fichier = fichier + "Build(2) -- après le bloc\n"
        nouveau = outil.remplacer_bloc(fichier, bloc2)
        self.assertEqual(nouveau, "-- en-tete\nBuild(1)\n\n" + bloc2 + "\nBuild(2) -- après le bloc\n")
        self.assertEqual(outil.remplacer_bloc(nouveau, bloc2), nouveau)

    def test_builds_lua_contient_le_bloc(self):
        with open(os.path.join(ICI, "..", "Builds.lua"), encoding="utf-8") as f:
            texte = f.read()
        self.assertEqual(texte.count(outil.DEBUT), 1)
        self.assertEqual(texte.count(outil.FIN), 1)


if __name__ == "__main__":
    unittest.main(verbosity=2)
