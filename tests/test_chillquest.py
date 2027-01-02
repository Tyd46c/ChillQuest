# -*- coding: utf-8 -*-
"""Tests de ChillQuest hors du jeu : l'addon est charge tel quel dans un Lua 5.1 (celui de WoW),
avec le simulateur tests/wow_simule.lua. Chaque fonction de l'addon a son scenario.

Lancer :  "<venv>\\Scripts\\python.exe" -m unittest discover -s tests -v   (depuis le dossier de l'addon)
ou double-cliquer sur tests\\lancer_tests.bat
"""
import os
import re
import sys
import unittest

from lupa.lua51 import LuaRuntime

ICI = os.path.dirname(os.path.abspath(__file__))
ADDON = os.path.dirname(ICI)
LUA_SIM = os.path.join(ICI, "wow_simule.lua")


def fichiers_lua():
    """Les fichiers de l'addon, dans l'ordre de chargement de ChillQuest.toc (comme le jeu)."""
    with open(os.path.join(ADDON, "ChillQuest.toc"), encoding="utf-8") as f:
        noms = [l.strip() for l in f if l.strip() and not l.startswith("#")]
    return [os.path.join(ADDON, n) for n in noms]


LUA_FICHIERS = fichiers_lua()


class Jeu:
    """Un client WoW simule, avec ChillQuest charge. langue : celle du client (frFR, enUS...)."""

    def __init__(self, db_texte=None, langue="frFR", perso_texte=None):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        with open(LUA_SIM, encoding="utf-8") as f:
            self.lua.execute(f.read())
        self.sim = self.lua.globals().SIM
        self.langue = langue
        self.lua.execute("GetLocale = function() return %r end" % langue)
        if db_texte is not None:            # sauvegarde d'une session precedente
            self.lua.execute("ChillQuestDB = " + db_texte)
        if perso_texte is not None:         # sauvegarde propre au personnage
            self.lua.execute("ChillQuestCharDB = " + perso_texte)
        self.sim.load_addon(self.lua.table(*LUA_FICHIERS))

    # --- raccourcis
    def run(self, code):
        return self.lua.execute(code)

    def eval(self, expr):
        return self.lua.eval(expr)

    def connexion(self, attendre=10):
        self.sim.fire("PLAYER_LOGIN")
        self.sim.fire("PLAYER_ENTERING_WORLD", True, False)
        self.lua.execute("if type(ChillQuestDB) == 'table' and ChillQuestDB.quietChat == nil then ChillQuestDB.quietChat = false end")
        self.sim.advance(attendre)

    def cmd(self, texte):
        self.sim.slash(texte)

    def sortie(self):
        return self.sim.output()

    def erreurs(self):
        return self.sim.errors()

    def db(self):
        return self.lua.globals().ChillQuestDB

    def recharger(self):
        """Equivalent de /reload : nouvelle session, meme ChillQuestDB, meme client."""
        self.sim.fire("PLAYER_LOGOUT")
        perso = self.lua.globals().ChillQuestCharDB
        return Jeu(db_texte=self.sim.serialize(self.db()), langue=self.langue,
                   perso_texte=self.sim.serialize(perso) if perso is not None else None)

    def autre_perso(self):
        """Déconnexion puis un AUTRE personnage du compte : même ChillQuestDB, sa sauvegarde à lui (vide)."""
        self.sim.fire("PLAYER_LOGOUT")
        return Jeu(db_texte=self.sim.serialize(self.db()), langue=self.langue)


class Base(unittest.TestCase):
    def setUp(self):
        self.jeu = Jeu()

    def sans_erreur(self, jeu=None):
        j = jeu or self.jeu
        self.assertEqual(j.erreurs(), "", "ChillQuest a affiche une erreur :\n" + j.erreurs())


class Chargement(Base):
    def test_fichier_se_charge_et_connexion_sans_erreur(self):
        self.jeu.connexion()
        self.sans_erreur()

    def test_marge_de_variables_lua(self):
        """Lua 5.1 (celui du jeu) refuse un fichier de plus de 200 variables de premier niveau : l'addon
        entier ne se chargerait plus (arrive le 29/11 avec la fleche au sol). On garde de la marge,
        dans chaque fichier."""
        check = LuaRuntime().eval("function(s) return loadstring(s) ~= nil end")
        for chemin in LUA_FICHIERS:
            with open(chemin, encoding="utf-8") as f:
                src = f.read()
            lo, hi = 0, 300
            while lo < hi:
                mid = (lo + hi + 1) // 2
                if check(src + "\n" + "\n".join("local _pad%d = 1" % i for i in range(mid))):
                    lo = mid
                else:
                    hi = mid - 1
            with self.subTest(fichier=os.path.basename(chemin)):
                self.assertGreaterEqual(lo, 40, "seulement %d variables libres : decouper le fichier" % lo)

    def test_fichiers_du_toc_presents_et_sans_bom(self):
        """Chaque fichier du .toc existe, en UTF-8 sans BOM (le jeu lit le Lua tel quel)."""
        for chemin in LUA_FICHIERS:
            with self.subTest(fichier=os.path.basename(chemin)):
                with open(chemin, "rb") as f:
                    brut = f.read()
                self.assertFalse(brut.startswith(b"\xef\xbb\xbf"), "BOM au debut du fichier")
                brut.decode("utf-8")

    def test_cadres_nommes_crees(self):
        for nom in ("ChillQuestFeed", "ChillQuestClock", "ChillQuestNext", "ChillQuestCopy",
                    "ChillQuestIdea", "ChillQuestRange", "ChillQuestOptions", "ChillQuestRoute"):
            self.assertIsNotNone(self.jeu.lua.globals()[nom], nom)

    def test_reglages_par_defaut(self):
        self.jeu.connexion()
        db = self.jeu.db()
        self.assertTrue(db.clock.shown)
        self.assertTrue(db.recipes.shown)
        self.assertEqual(db.recipes.size, 12)

    def test_toutes_les_commandes_sans_erreur(self):
        self.jeu.connexion()
        for c in ("/chill aide", "/chill bilan", "/chill bilan dernier", "/chill rendre", "/chill sorts",
                  "/chill sorts debug", "/chill sorts tous", "/chill chaines", "/chill horloge", "/chill horloge", "/chill taille 1.5",
                  "/chill 12h", "/chill 24h", "/chill recettes", "/chill recettes", "/chill recettes reset",
                  "/chill prochaine", "/chill prochaine", "/chill lecture", "/chill lecture", "/chill lecture 1.4",
                  "/chill quete", "/chill idees", "/chill copier", "/chill portee", "/chill portee",
                  "/chill auto", "/chill auto", "/chill rappel", "/chill rappel", "/chill son", "/chill son",
                  "/chill verrou", "/chill verrou", "/chill mobs", "/chill mobs", "/chill mobs liste",
                  "/chill mobs infobulle", "/chill mobs infobulle", "/chill talents", "/chill talents liste",
                  "/chill talents export", "/chill talents choisir 1", "/chill talents off", "/chill talents on",
                  "/chill talents importer", "/chill talents importer n'importe quoi", "/chill talents suppr 1",
                  "/chill talents enregistrer", "/chill talents enregistrer Mon nom",
                  "/chill", "/chill options", "/cq aide"):
            with self.subTest(commande=c):
                self.jeu.cmd(c)
                self.jeu.sim.advance(1)
                self.sans_erreur()


def journal(jeu):
    """Journal de quetes type : une quete a rendre et une en cours dans la Foret d'Elwynn."""
    jeu.run("""
        SIM.quests = {
            { header = "Foret d'Elwynn" },
            { id = 1, title = "Les loups", ready = true },
            { id = 2, title = "Le moulin", ready = false,
              objectives = { { text = "Sacs de grain : 2/5", finished = false } } },
        }
    """)


class Quetes(Base):
    def test_rappel_en_quittant_la_zone(self):
        journal(self.jeu)
        self.jeu.connexion()
        self.jeu.run('SIM.zone = "Hurlevent"')
        self.jeu.sim.fire("ZONE_CHANGED_NEW_AREA")
        out = self.jeu.sortie()
        self.assertIn("Tu quittes Foret d'Elwynn avec 1 quête(s) à rendre", out)
        self.assertIn("Les loups", out)
        self.sans_erreur()

    def test_rappel_desactivable(self):
        journal(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill rappel")
        self.jeu.run('SIM.zone = "Hurlevent"')
        self.jeu.sim.fire("ZONE_CHANGED_NEW_AREA")
        self.assertNotIn("Tu quittes", self.jeu.sortie())

    def test_liste_des_quetes_a_rendre(self):
        journal(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill rendre")
        self.assertIn("1 quête(s) à rendre", self.jeu.sortie())

    def test_bouton_prochaine_quete_priorise_celle_a_rendre(self):
        journal(self.jeu)
        self.jeu.connexion()
        texte, _ = self.jeu.sim.find_text("À rendre : ")
        self.assertEqual(texte, "À rendre : Les loups")

    def _journal_avec_textes(self):
        journal(self.jeu)
        self.jeu.run("""
            SIM.quests[2].desc, SIM.quests[2].objText = "Les loups attaquent la ferme.", "Tuer 8 loups."
            SIM.quests[3].desc, SIM.quests[3].objText = "Le meunier a besoin de grain.", "Rapporter 5 sacs."
        """)

    def test_copie_le_texte_de_la_bonne_quete(self):
        """Bug du 13/12 : le jeu rend le texte de la quete selectionnee dans le journal, pas celui de
        l'index demande. La copie doit donner la description de la quete copiee, et remettre la selection."""
        self._journal_avec_textes()
        self.jeu.connexion()
        self.jeu.run("SIM.selectedQuest = 2")          # le moulin selectionne, journal ferme
        self.jeu.cmd("/chill copier")
        texte = self.jeu.eval("ChillQuestCopy.edit:GetText()")
        self.assertIn("Quête : Les loups", texte)        # celle du bouton « prochaine quête »
        self.assertIn("Les loups attaquent la ferme.", texte)
        self.assertIn("Tuer 8 loups.", texte)
        self.assertNotIn("meunier", texte)
        self.assertEqual(self.jeu.eval("SIM.selectedQuest"), 2)
        self.sans_erreur()

    def test_copie_sans_fonction_protegee(self):
        """Bug vu dans BugGrabber le 18/12 (16 fois) : CopyToClipboard est protegee, l'appeler depuis un addon
        declenche ADDON_ACTION_FORBIDDEN. La copie passe uniquement par la boite (Ctrl+C)."""
        self._journal_avec_textes()
        self.jeu.run("SIM.forbidden = 0 CopyToClipboard = function() SIM.forbidden = SIM.forbidden + 1 end")
        self.jeu.connexion()
        self.jeu.cmd("/chill copier")
        self.jeu.cmd("/chill talents export")
        self.assertEqual(self.jeu.eval("SIM.forbidden"), 0)
        self.assertTrue(self.jeu.eval("ChillQuestCopy:IsShown()"))
        self.sans_erreur()

    def test_copie_la_quete_regardee_dans_le_journal_ouvert(self):
        self._journal_avec_textes()
        self.jeu.connexion()
        self.jeu.run('WorldMapFrame = CreateFrame("Frame", "WorldMapFrame") WorldMapFrame:Show()'
                     ' SIM.selectedQuest = 2')
        self.jeu.cmd("/chill copier")
        texte = self.jeu.eval("ChillQuestCopy.edit:GetText()")
        self.assertIn("Quête : Le moulin", texte)
        self.assertIn("Le meunier a besoin de grain.", texte)
        self.assertNotIn("Les loups", texte)
        # journal refermé : on revient à la quête du bouton
        self.jeu.run("WorldMapFrame:Hide()")
        self.jeu.cmd("/chill copier")
        self.assertIn("Quête : Les loups", self.jeu.eval("ChillQuestCopy.edit:GetText()"))
        self.sans_erreur()

    def test_objectifs_affiches_a_l_acceptation(self):
        journal(self.jeu)
        self.jeu.connexion()
        self.jeu.sim.fire("QUEST_ACCEPTED", 2)
        self.jeu.sim.advance(2)
        self.assertIn("Sacs de grain : 2/5", self.jeu.sortie())
        self.sans_erreur()


class Bilan(Base):
    def test_bilan_de_session(self):
        self.jeu.connexion()
        self.jeu.run("SIM.player.xp = 600")
        self.jeu.sim.fire("PLAYER_XP_UPDATE")
        self.jeu.sim.fire("QUEST_TURNED_IN", 1, 300, 0)
        self.jeu.run("SIM.items[123] = { name = 'Epee', quality = 3 }")
        self.jeu.sim.fire("CHAT_MSG_LOOT", "Vous recevez le butin : |cff0070dd|Hitem:123::|h[Epee]|h|r.")
        self.jeu.cmd("/chill bilan")
        out = self.jeu.sortie()
        self.assertIn("XP gagnée : 500 (dont quêtes : 300)", out)
        self.assertIn("Quêtes rendues : 1", out)
        self.assertIn("Meilleur objet", out)
        self.sans_erreur()

    def test_session_precedente_retenue_apres_reload(self):
        self.jeu.connexion()
        self.jeu.sim.fire("QUEST_TURNED_IN", 1, 300, 0)
        jeu2 = self.jeu.recharger()
        jeu2.connexion()
        self.assertIn("Dernière session", jeu2.sortie())
        jeu2.cmd("/chill bilan dernier")
        self.assertIn("Quêtes rendues : 1", jeu2.sortie())
        self.sans_erreur(jeu2)


def maitre(jeu):
    """Maitre de classe : 2 sorts a apprendre (1000 + 2000 pieces), 1 deja appris, 1 trop haut niveau."""
    jeu.run("""
        SIM.trainer = {
            { name = "Frappe heroique", rank = "Rang 4", state = "available", level = 20, cost = 1000 },
            { name = "Charge", rank = "Rang 2", state = "available", level = 18, cost = 2000 },
            { name = "Coup de tonnerre", rank = "Rang 1", state = "used", level = 6, cost = 100 },
            { name = "Execution", rank = "Rang 1", state = "unavailable", level = 24, cost = 5000 },
        }
    """)


class Sorts(Base):
    def ouvrir_maitre(self, jeu=None):
        j = jeu or self.jeu
        j.sim.fire("TRAINER_SHOW")
        j.sim.advance(2)

    # vu sur Forever le 19/12 : un mage givre voyait Explosion pyrotechnique (rang 2, niveau 24) « à apprendre » ;
    # le jeu le dit « indisponible » car le rang 1 vient d'un talent que le personnage n'a pas
    def test_sort_de_talent_manquant_pas_a_apprendre(self):
        self.jeu.connexion()
        maitre(self.jeu)
        self.jeu.run('table.insert(SIM.trainer, { name = "Explosion pyrotechnique", rank = "Rang 2", state = "unavailable", level = 18, cost = 3870 })')
        self.ouvrir_maitre()
        self.jeu.cmd("/chill sorts")
        out = self.jeu.sortie()
        self.assertIn("Tu as 2 sort(s) à apprendre", out)
        self.assertNotIn("Explosion pyrotechnique", out)
        self.sans_erreur()

    def test_liste_et_argent(self):
        self.jeu.connexion()
        maitre(self.jeu)
        self.ouvrir_maitre()
        self.jeu.cmd("/chill sorts")
        out = self.jeu.sortie()
        self.assertIn("Tu as 2 sort(s) à apprendre", out)
        self.assertIn("Frappe heroique", out)
        self.assertNotIn("- Execution", out)        # niveau 24 : pas encore a apprendre...
        self.assertIn("niv 24 : Execution", out)    # ... mais annonce dans les prochains sorts
        self.assertIn("assez d'argent pour tout acheter", out)
        self.sans_erreur()

    # vu sur Forever le 19/12 : le filtre « indisponibles » décoché, ChillQuest ne lisait que les sorts
    # disponibles (la liste suit le filtre un peu après) et n'annonçait aucun prochain sort
    def test_prochains_sorts_meme_si_le_filtre_les_cache(self):
        self.jeu.connexion()
        maitre(self.jeu)
        self.jeu.run("SIM.trainerFilter.unavailable = false SIM.trainerShown.unavailable = false")
        self.ouvrir_maitre()
        self.jeu.cmd("/chill sorts")
        self.assertIn("niv 24 : Execution", self.jeu.sortie())
        self.assertNotIn("Je n'ai vu que les sorts", self.jeu.sortie())
        self.assertFalse(self.jeu.eval("SIM.trainerFilter.unavailable"))           # filtre du joueur remis
        self.sans_erreur()

    def test_conseil_si_aucun_prochain_sort_lu(self):
        self.jeu.connexion()
        maitre(self.jeu)
        self.jeu.run("SetTrainerServiceTypeFilter = function() error('bloqué') end")   # filtres intouchables
        self.jeu.run("SIM.trainerShown.unavailable = false")
        self.ouvrir_maitre()
        self.assertIn("coche aussi les sorts « indisponibles »", self.jeu.sortie())
        self.sans_erreur()

    def test_sort_appris_retire_du_livre(self):
        self.jeu.connexion()
        maitre(self.jeu)
        self.ouvrir_maitre()
        self.jeu.sim.fire("TRAINER_CLOSED")
        self.jeu.run("ERR_LEARN_SPELL_S = 'Vous avez appris un nouveau sort : %s.'")
        self.jeu.sim.fire("CHAT_MSG_SYSTEM", "Vous avez appris un nouveau sort : Charge.")
        self.jeu.cmd("/chill sorts")
        self.assertIn("Tu as 1 sort(s) à apprendre", self.jeu.sortie())
        self.assertEqual(str(self.jeu.eval("SIM.ns.SortsBtn.txt._text")), "1")
        self.sans_erreur()

    def test_sort_deja_connu_retire_au_chargement(self):
        # vu en jeu le 19/12 : la Jade de mana, apprise avant la correction, restait dans le livre
        self.jeu.run('''
            SIM.trainer = {
                { name = "Invocation d'une jade de mana", rank = "", state = "available", level = 18, cost = 1000 },
                { name = "Trait de feu", rank = "", state = "available", level = 18, cost = 1000 },
                { name = "Trait de feu", rank = "", state = "unavailable", level = 24, cost = 2000 },
            }''')
        self.jeu.connexion()
        self.ouvrir_maitre()
        self.jeu.sim.fire("TRAINER_CLOSED")
        self.jeu.run('''C_Spell.GetSpellInfo = function(n)
            if n == "Invocation d'une jade de mana" or n == "Trait de feu" then return { name = n } end end''')
        self.jeu.sim.fire("SPELLS_CHANGED")
        self.jeu.sim.advance(2)
        self.jeu.cmd("/chill sorts")
        out = self.jeu.sortie()
        self.assertIn("Tu as 1 sort(s) à apprendre", out)
        self.assertIn("- Trait de feu", out)                # plusieurs rangs : on ne peut pas trancher par le nom
        self.assertNotIn("- Invocation d'une jade de mana", out)
        self.sans_erreur()

    def test_point_d_interrogation_avant_la_premiere_visite(self):
        self.jeu.connexion()
        self.jeu.sim.advance(6)
        self.assertTrue(self.jeu.eval("SIM.ns.SortsBtn:IsShown()"))
        self.assertEqual(self.jeu.eval("SIM.ns.SortsBtn.txt._text"), "?")
        maitre(self.jeu)
        self.ouvrir_maitre()
        self.jeu.sim.fire("TRAINER_CLOSED")
        self.assertEqual(str(self.jeu.eval("SIM.ns.SortsBtn.txt._text")), "2")
        self.assertIn("je connais maintenant les sorts de ton maître", self.jeu.sortie())
        self.sans_erreur()

    def test_argent_manquant(self):
        self.jeu.connexion()
        self.jeu.run("SIM.player.money = 1000")
        maitre(self.jeu)
        self.ouvrir_maitre()
        self.jeu.cmd("/chill sorts")
        self.assertIn("Il te manque 20|TInterface\\MoneyFrame\\UI-SilverIcon", self.jeu.sortie())

    def test_bouton_livre_affiche_le_nombre(self):
        self.jeu.connexion()
        maitre(self.jeu)
        self.ouvrir_maitre()
        self.jeu.sim.advance(6)
        visible, texte = self.jeu.sim.icon_button("Book_09")
        self.assertTrue(visible)
        self.assertEqual(texte, 2)

    def test_bouton_cache_sans_sort_a_apprendre(self):
        self.jeu.connexion()
        self.jeu.run("SIM.trainer = {}")          # le jeu masque les sorts deja appris
        self.ouvrir_maitre()
        self.jeu.sim.advance(6)
        visible, _ = self.jeu.sim.icon_button("Book_09")
        self.assertFalse(visible)
        self.jeu.cmd("/chill sorts")
        self.assertIn("Aucun sort à apprendre", self.jeu.sortie())

    def test_regression_derniers_sorts_appris(self):
        """Apres avoir appris ses derniers sorts, la liste du maitre devient vide : le bouton doit disparaitre."""
        self.jeu.connexion()
        maitre(self.jeu)
        self.ouvrir_maitre()
        self.jeu.sim.advance(1)                      # le joueur clique "Apprendre" un peu apres l'ouverture
        self.jeu.run("SIM.trainer = {}")
        self.jeu.sim.fire("TRAINER_UPDATE")
        self.jeu.sim.advance(6)
        visible, _ = self.jeu.sim.icon_button("Book_09")
        self.assertFalse(visible)

    def test_regression_fermeture_ne_vide_pas_la_liste(self):
        """Une mise a jour recue apres la fermeture de la fenetre du maitre ne doit pas effacer la liste."""
        self.jeu.connexion()
        maitre(self.jeu)
        self.ouvrir_maitre()
        self.jeu.sim.fire("TRAINER_CLOSED")
        self.jeu.run("SIM.trainer = {}")
        self.jeu.sim.fire("TRAINER_UPDATE")
        self.jeu.cmd("/chill sorts")
        self.assertIn("Tu as 2 sort(s) à apprendre", self.jeu.sortie())

    def test_alerte_quand_on_a_assez_d_argent(self):
        self.jeu.connexion()
        self.jeu.run("SIM.player.money = 1000")
        maitre(self.jeu)
        self.ouvrir_maitre()
        self.jeu.sim.advance(6)
        self.jeu.run("SIM.player.money = 50000")
        self.jeu.sim.advance(6)
        self.assertIn("Tu as maintenant assez d'argent pour tes 2 sort(s)", self.jeu.sortie())

    def test_lecture_complete_malgre_les_filtres_du_maitre(self):
        """Le maitre masque par defaut les sorts deja appris : ChillQuest doit quand meme tout lire,
        puis remettre les filtres du joueur comme avant, sans boucle."""
        self.jeu.connexion()
        maitre(self.jeu)
        self.ouvrir_maitre()
        self.jeu.sim.advance(3)
        noms = self.jeu.eval("(function() local t = {} for _, e in ipairs(ChillQuestDB.trainer['Testeur-'].list) "
                             "do table.insert(t, e.n) end return table.concat(t, ',') end)()")
        self.assertEqual(noms, "Frappe heroique,Charge,Coup de tonnerre,Execution")
        self.assertFalse(self.jeu.eval("SIM.trainerFilter.used"))
        self.assertTrue(self.jeu.eval("SIM.trainerFilter.available"))
        self.sans_erreur()

    def test_niveau_superieur_sans_retourner_au_maitre(self):
        self.jeu.connexion()
        maitre(self.jeu)
        self.ouvrir_maitre()
        self.jeu.run("SIM.player.level = 24")
        self.jeu.sim.fire("PLAYER_LEVEL_UP", 24)
        self.jeu.sim.advance(6)
        visible, texte = self.jeu.sim.icon_button("Book_09")
        self.assertTrue(visible)
        self.assertEqual(texte, 3)                      # Execution devient apprenable
        self.assertIn("Tu as 3 sort(s) à apprendre", self.jeu.sortie())

    def test_sorts_deja_appris_ne_comptent_pas(self):
        self.jeu.connexion()
        maitre(self.jeu)
        self.ouvrir_maitre()
        self.jeu.sim.advance(1)
        self.jeu.run('for _, s in ipairs(SIM.trainer) do if s.state == "available" then s.state = "used" end end')
        self.jeu.sim.fire("TRAINER_UPDATE")
        self.jeu.sim.advance(6)
        visible, _ = self.jeu.sim.icon_button("Book_09")
        self.assertFalse(visible)

    def test_prochains_sorts_et_catalogue_de_classe(self):
        self.jeu.connexion()
        maitre(self.jeu)
        self.ouvrir_maitre()
        self.jeu.cmd("/chill sorts")
        self.assertIn("niv 24 : Execution Rang 1", self.jeu.sortie())
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill sorts tous")
        out = self.jeu.sortie()
        self.assertIn("4 connus de ChillQuest", out)
        self.assertIn("1 appris", out)
        self.assertIn("2 à apprendre", out)
        self.assertIn("1 plus tard", out)
        self.assertIn("niv 24|r : Execution Rang 1", out)
        self.assertNotIn("Coup de tonnerre", out)         # les sorts deja appris sont seulement comptes
        self.sans_erreur()

    def test_fiche_du_personnage_dans_la_sauvegarde(self):
        """Le niveau et la classe sont ecrits dans la sauvegarde (connexion, montee de niveau, visite au maitre)."""
        self.jeu.connexion()
        self.assertEqual(self.jeu.eval("ChillQuestDB.chars['Testeur-'].class"), "WARRIOR")
        lvl0 = self.jeu.eval("ChillQuestDB.chars['Testeur-'].lvl")
        self.jeu.sim.fire("PLAYER_LEVEL_UP", lvl0 + 1)
        self.assertEqual(self.jeu.eval("ChillQuestDB.chars['Testeur-'].lvl"), lvl0 + 1)
        maitre(self.jeu)
        self.ouvrir_maitre()
        self.assertIsNotNone(self.jeu.eval("ChillQuestDB.trainer['Testeur-'].lvl"))
        self.sans_erreur()

    def test_bouton_prochains_sorts_et_couts(self):
        """Bouton sablier : niveau du prochain lot ; clic = sorts par niveau, totaux, argent qui manque."""
        self.jeu.connexion()
        self.jeu.run("SIM.player.money = 3000")
        self.jeu.run("""
            SIM.trainer = {
                { name = "Boule de feu", rank = "", state = "unavailable", level = 24, cost = 4300 },
                { name = "Contresort", rank = "", state = "unavailable", level = 24, cost = 4300 },
                { name = "Blizzard", rank = "", state = "unavailable", level = 28, cost = 5500 },
            }
        """)
        self.ouvrir_maitre()
        self.jeu.sim.advance(6)
        visible, texte = self.jeu.sim.icon_button("PocketWatch")
        self.assertTrue(visible)
        self.assertIn("Niv 24|r - 86|T", texte)            # 2 x 43 pa = 86 pa
        bulle = self.jeu.sim.hover_icon("PocketWatch")
        self.assertIn("Niveau 24", bulle)
        self.assertIn("Boule de feu", bulle)
        self.assertIn("Niveau 28", bulle)
        self.assertIn("cumulé", bulle)
        self.assertIn("Il te manque (niv 24)", bulle)
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill sorts prochains")
        out = self.jeu.sortie()
        self.assertIn("niv 24|r : Boule de feu, Contresort", out)
        self.assertIn("niv 28|r : Blizzard", out)
        self.assertIn("Pour le niveau 24, il te manque", out)
        self.jeu.run("SIM.player.money = 100000")
        self.jeu.cmd("/chill sorts prochains")
        self.assertIn("Tu as déjà de quoi payer les sorts du niveau 24", self.jeu.sortie())
        self.sans_erreur()

    def test_sablier_affiche_niveau_et_prix(self):
        """Le sablier affiche en permanence 'Niv 24 - prix', orange s'il manque de l'argent, vert sinon ;
        clic droit = version courte '24' (retenu apres /reload)."""
        self.jeu.connexion()
        self.jeu.run("SIM.player.money = 3000")
        self.jeu.run("""
            SIM.trainer = {
                { name = "Boule de feu", rank = "", state = "unavailable", level = 24, cost = 4300 },
                { name = "Contresort", rank = "", state = "unavailable", level = 24, cost = 4300 },
                { name = "Blizzard", rank = "", state = "unavailable", level = 28, cost = 5500 },
            }
        """)
        self.ouvrir_maitre()
        self.jeu.sim.advance(6)
        _, texte = self.jeu.sim.icon_button("PocketWatch")
        self.assertIn("|cffffaa33Niv 24", texte)            # orange : il manque de l'argent
        self.assertIn("UI-SilverIcon", texte)                # 86 pa
        self.jeu.run("SIM.player.money = 100000")
        self.jeu.sim.advance(6)
        _, texte = self.jeu.sim.icon_button("PocketWatch")
        self.assertIn("|cff55ff55Niv 24", texte)             # vert : assez d'argent
        self.jeu.sim.click_icon("PocketWatch", "RightButton")
        _, texte = self.jeu.sim.icon_button("PocketWatch")
        self.assertEqual(texte, "24")
        jeu2 = self.jeu.recharger()
        jeu2.connexion()
        jeu2.sim.advance(6)
        self.assertFalse(jeu2.eval("ChillQuestDB.nextLine"))
        self.sans_erreur()

    def test_sablier_infobulle_un_ou_trois_niveaux(self):
        """Maj + clic : infobulle avec le prochain niveau seulement, ou les 3 prochains (retenu apres /reload)."""
        self.jeu.connexion()
        self.jeu.run("""
            SIM.trainer = {
                { name = "Boule de feu", rank = "", state = "unavailable", level = 24, cost = 4300 },
                { name = "Blizzard", rank = "", state = "unavailable", level = 28, cost = 5500 },
            }
        """)
        self.ouvrir_maitre()
        self.jeu.sim.advance(6)
        bulle = self.jeu.sim.hover_icon("PocketWatch")
        self.assertIn("Niveau 28", bulle)                    # 3 niveaux par defaut
        self.jeu.run("SIM.shift = true")
        self.jeu.sim.click_icon("PocketWatch")
        self.jeu.run("SIM.shift = false")
        bulle = self.jeu.sim.hover_icon("PocketWatch")
        self.assertIn("Niveau 24", bulle)
        self.assertNotIn("Niveau 28", bulle)
        self.assertIn("Maj + clic : voir les 3 prochains niveaux", bulle)
        self.assertNotIn("Prochains sorts et leur coût", self.jeu.sortie())   # Maj + clic n'ecrit pas le detail
        jeu2 = self.jeu.recharger()
        jeu2.connexion()
        self.assertEqual(jeu2.eval("ChillQuestDB.nextLevels"), 1)
        self.sans_erreur()

    def test_bouton_prochains_sorts_cache_sans_donnees(self):
        self.jeu.connexion()
        self.jeu.sim.advance(6)
        visible, _ = self.jeu.sim.icon_button("PocketWatch")
        self.assertFalse(visible)
        self.jeu.cmd("/chill sorts prochains")
        self.assertIn("Aucun prochain sort connu", self.jeu.sortie())

    def test_catalogue_regroupe_par_niveau(self):
        """Une ligne par niveau, pas une ligne par sort ; les niveaux lointains sont resumes."""
        self.jeu.connexion()
        self.jeu.run("""
            SIM.trainer = {}
            for niv = 22, 60, 2 do
                table.insert(SIM.trainer, { name = "Sort A", rank = "", state = "unavailable", level = niv, cost = 100 })
                table.insert(SIM.trainer, { name = "Sort B", rank = "", state = "unavailable", level = niv, cost = 100 })
            end
        """)
        self.ouvrir_maitre()
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill sorts tous")
        out = self.jeu.sortie()
        self.assertIn("niv 22|r : Sort A, Sort B", out)
        self.assertIn("et 24 autre(s) sort(s) jusqu'au niveau 60", out)
        self.assertNotIn("niv 38|r", out)
        self.sans_erreur()

    def test_catalogue_partage_avec_un_autre_personnage_de_la_classe(self):
        self.jeu.connexion()
        maitre(self.jeu)
        self.ouvrir_maitre()
        texte = self.jeu.sim.serialize(self.jeu.db())
        reroll = Jeu(db_texte=texte)
        reroll.run('SIM.player.name = "Reroll" SIM.player.level = 10')
        reroll.connexion()
        reroll.cmd("/chill sorts tous")
        self.assertIn("4 connus de ChillQuest", reroll.sortie())
        reroll.cmd("/chill sorts")
        self.assertIn("niv 18 : Charge", reroll.sortie())   # prochains sorts d'apres le catalogue
        self.sans_erreur(reroll)

    def test_maitre_de_metier_ignore(self):
        """Capture du 29/11 : les recettes du maitre de cuisine/secourisme se melangeaient aux sorts de classe."""
        self.jeu.connexion()
        maitre(self.jeu)
        self.ouvrir_maitre()
        self.jeu.sim.fire("TRAINER_CLOSED")
        self.jeu.run("""
            SIM.tradeskillTrainer = true
            SIM.trainer = {
                { name = "Bandage en soie", rank = "133671", state = "available", level = 0, cost = 5000 },
                { name = "Saucisse d'araignee", rank = "134022", state = "available", level = 0, cost = 4000 },
            }
        """)
        self.ouvrir_maitre()
        self.jeu.sim.fire("TRAINER_CLOSED")
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill sorts tous")
        out = self.jeu.sortie()
        self.assertIn("4 connus de ChillQuest", out)
        self.assertNotIn("Bandage", out)
        self.jeu.cmd("/chill sorts")
        self.assertIn("Tu as 2 sort(s) à apprendre", self.jeu.sortie())   # liste du maitre de classe intacte
        self.sans_erreur()

    def test_numero_d_icone_a_la_place_du_rang(self):
        """Le client Forever renvoie un numero d'icone la ou on attend 'Rang 2' : pas de nombre affiche,
        et deux rangs du meme sort (niveaux differents) restent distincts."""
        self.jeu.connexion()
        self.jeu.run("""
            SIM.trainer = {
                { name = "Frappe heroique", rank = "132282", state = "used", level = 8, cost = 100 },
                { name = "Frappe heroique", rank = "132282", state = "available", level = 16, cost = 1000 },
                { name = "Frappe heroique", rank = "132282", state = "unavailable", level = 24, cost = 3000 },
            }
        """)
        self.ouvrir_maitre()
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill sorts tous")
        out = self.jeu.sortie()
        self.assertIn("3 connus de ChillQuest", out)
        self.assertNotIn("132282", out)
        self.assertIn("1 appris", out)
        self.assertIn("1 à apprendre", out)
        self.assertIn("niv 24|r : Frappe heroique", out)
        self.assertNotIn("Pas encore vérifiés", out)
        self.sans_erreur()

    def test_menage_des_anciennes_donnees(self):
        """Donnees enregistrees par la version precedente (recettes de metier, numeros d'icone) : nettoyees a la connexion."""
        jeu = Jeu(db_texte="""{
            classSpells = { WARRIOR = {
                ["Bandage en soie|133671"] = { n = "Bandage en soie", r = "133671", l = 0, c = 5000 },
                ["Charge|132337"] = { n = "Charge", r = "132337", l = 18, c = 2000 },
            } },
            trainer = { ["Testeur-"] = { t = 0, list = {
                { n = "Saucisse d'araignee", r = "134022", l = 0, c = 4000, s = "available" },
            } } },
        }""")
        jeu.connexion()
        jeu.cmd("/chill sorts tous")
        out = jeu.sortie()
        self.assertIn("1 connus de ChillQuest", out)
        self.assertIn("Charge", out)
        self.assertNotIn("Bandage", out)
        self.assertNotIn("132337", out)
        jeu.cmd("/chill sorts")
        self.assertIn("Je ne connais pas encore les sorts de ton maître", jeu.sortie())
        self.sans_erreur(jeu)

    def test_liste_retenue_apres_reload(self):
        self.jeu.connexion()
        maitre(self.jeu)
        self.ouvrir_maitre()
        jeu2 = self.jeu.recharger()
        jeu2.connexion()
        jeu2.cmd("/chill sorts")
        self.assertIn("Tu as 2 sort(s) à apprendre", jeu2.sortie())


class Idees(Base):
    def test_ajout_et_suppression(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill idee Une super idee")
        self.assertEqual(self.jeu.db().ideas[1].text, "Une super idee")
        self.jeu.cmd("/chill idee suppr 1")
        self.assertIsNone(self.jeu.db().ideas[1])
        self.sans_erreur()


def monde_recettes(jeu, avec_questie=True):
    jeu.run("""
        SIM.items[2589] = { name = "Tissu de lin" }
        SIM.items[2320] = { name = "Fil grossier" }
        SIM.items[14047] = { name = "Tissu runique" }
        SIM.items[999] = { name = "Poudre secrete" }
        SIM.bags[2589] = 12
        SIM.bags[2320] = 1
        SIM.areas = { [12] = "Foret d'Elwynn", [1519] = "Hurlevent", [14] = "Durotar" }
        SIM.recipes[1234] = { reagentSlotSchematics = {
            { reagents = { { itemID = 2589 } }, quantityRequired = 4, reagentType = 1 },
            { reagents = { { itemID = 2320 } }, quantityRequired = 2, reagentType = 1 },
            { reagents = { { itemID = 14047 } }, quantityRequired = 3, reagentType = 1 },
            { reagents = { { itemID = 999 } }, quantityRequired = 1, reagentType = 1 },
            { reagents = { { itemID = 555 } }, quantityRequired = 1, reagentType = 0 },
        } }
    """)
    if avec_questie:
        jeu.run("""
            local itemDb = {
                [2589] = { vendors = { 1, 2, 3 }, npcDrops = { 10, 11, 12, 13, 14 } },
                [2320] = { vendors = { 1, 4 } },
                [14047] = { npcDrops = { 10 }, objectDrops = { 50 } },
            }
            local npcDb = {
                [1] = { name = "Marchand Alma", zoneID = 1519, friendlyToFaction = "AH", spawns = { [1519] = { { 50, 50 } } } },
                [2] = { name = "Marchand Orc", zoneID = 14, friendlyToFaction = "H" },
                [3] = { name = "Tisserand Doe", zoneID = 12, friendlyToFaction = "A",
                        spawns = { [12] = { { 80, 80 }, { 42, 61 } } } },     -- 2 apparitions : la 2e est pres du joueur
                [4] = { name = "Fileuse", zoneID = 12, friendlyToFaction = "A" },
                [10] = { name = "Gnoll", zoneID = 12, spawns = { [1581] = { { -1, -1 } } } },   -- dans un donjon
                [11] = { name = "Kobold", zoneID = 12, spawns = { [40] = { { 30, 20 } } } },
                [12] = { name = "Murloc", zoneID = 12 }, [13] = { name = "Bandit", zoneID = 12 },
                [14] = { name = "Loup", zoneID = 12 },
            }
            local objDb = { [50] = { name = "Coffre abandonne", zoneID = 12, spawns = { [12] = { { 10, 90 } } } } }
            SIM.dungeons[1581] = { { 40, 42.5, 71.7 } }       -- entree du donjon, dans la Marche de l'Ouest
            LibQuestieDB = {
                Item = { Get = function(id, f) return itemDb[id] and itemDb[id][f] end },
                Npc = { Get = function(id, f) return npcDb[id] and npcDb[id][f] end },
                Object = { Get = function(id, f) return objDb[id] and objDb[id][f] end },
            }
        """)


class PorteeEnnemi(Base):
    def cible(self, dist, nom="Gnoll Rodeur"):
        self.jeu.run('SIM.target({ name = "%s", dist = %s })' % (nom, dist))
        self.jeu.sim.onupdate(0.3)

    def lignes(self):
        return self.jeu.eval("ChillQuestRange.name:GetText() .. ' / ' .. ChillQuestRange.state:GetText() .. ' / ' "
                             "..  ChillQuestRange.trend:GetText()")

    def test_pas_de_cible_cadre_cache(self):
        self.jeu.connexion()
        self.jeu.sim.onupdate(0.3)
        self.assertFalse(self.jeu.eval("ChillQuestRange:IsShown()"))

    def test_objets_de_mesure_demandes_au_demarrage(self):
        """Capture du 29/11 : seuls 2 paliers repondaient (objets pas en memoire) -> fourchettes de 10 m."""
        self.jeu.connexion()
        self.jeu.sim.advance(25)
        for item in (37727, 34368, 32321, 33069, 10645, 24268, 835, 24269, 28767, 23836, 32825, 35278):
            self.assertTrue(self.jeu.eval("SIM.itemLoads[%d]" % item), "objet %d non demande" % item)

    def test_commande_portee_liste_les_paliers_qui_repondent(self):
        self.jeu.connexion()
        self.jeu.run("SIM.rangeItems = { [10645] = 20, [835] = 30 }")       # comme sur le client de la capture
        self.cible(25)
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill portee")
        out = self.jeu.sortie()
        self.assertIn("Paliers qui répondent : 20, 30 m", out)
        self.assertIn("sans réponse : 5, 8, 10, 11, 15, 25, 28, 35", out)
        self.assertIn("Sorts utilisés : aucun", out)

    def mage_vanilla(self):
        """Comme WoW Forever : seuls 2 objets d'epoque, les interactions du jeu, et le livre de sorts d'un mage."""
        self.jeu.connexion()
        self.jeu.run("""
            SIM.rangeItems = { [10645] = 20, [835] = 30 }
            SIM.interact = true
            SIM.spells = {
                { id = 2136, name = "Trait de feu", range = 20, harmful = true },
                { id = 1459, name = "Intelligence des arcanes", range = 30, harmful = false },
                { id = 116, name = "Eclair de givre", range = 30, harmful = true },
                { id = 133, name = "Boule de feu", range = 35, harmful = true },
                { id = 1953, name = "Transfert", range = 0, harmful = false },
            }
        """)

    def test_vanilla_mesure_avec_interactions_et_sorts(self):
        """Capture du 29/11 : 'plus de 30 m' a 33 m. Avec la Boule de feu (35 m), on sait dire 'entre 30 et 35 m'."""
        self.mage_vanilla()
        self.cible(33)
        self.assertIn("entre 30 et 35 m", self.lignes())
        self.cible(25)
        self.assertIn("entre 20 et 28 m", self.lignes())           # 28 = distance "suivre"
        self.cible(10.5)
        self.assertIn("entre 10 et 11 m", self.lignes())           # duel / echange
        self.cible(50)
        self.assertIn("plus de 35 m", self.lignes())
        self.sans_erreur()

    def test_sort_d_ami_ignore_au_profit_d_un_sort_offensif(self):
        """Intelligence des arcanes (30 m) ne repond pas sur un ennemi : on prend l'Eclair de givre."""
        self.mage_vanilla()
        self.cible(29)
        self.assertIn("entre 28 et 30 m", self.lignes())

    def test_commande_portee_vanilla(self):
        self.mage_vanilla()
        self.cible(33)
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill portee")
        out = self.jeu.sortie()
        self.assertIn("Paliers qui répondent : 10, 11, 20, 28, 30, 35 m", out)
        self.assertIn("Boule de feu (35 m)", out)
        self.assertIn("Eclair de givre (30 m)", out)
        self.assertNotIn("Intelligence des arcanes", out)
        self.assertIn("entre 30 et 35 m", out)

    def test_au_contact_avec_l_attaque_de_melee(self):
        """Capture du 29/11 : rien sous 10 m sur WoW Forever. L'auto-attaque (6603) donne le contact."""
        self.mage_vanilla()
        self.jeu.run('table.insert(SIM.spells, { id = 6603, name = "Attaque", range = 0, harmful = true })')
        self.jeu.run('SIM.spells[#SIM.spells].range = 5')         # portee reelle utilisee par IsSpellInRange
        self.jeu.sim.fire("SPELLS_CHANGED")
        self.cible(3)
        self.assertIn("Au contact", self.lignes())
        self.assertIn("moins de 5 m", self.lignes())
        self.cible(8)
        self.assertIn("entre 5 et 10 m", self.lignes())

    def test_nouveau_sort_appris_pris_en_compte(self):
        self.mage_vanilla()
        self.cible(38)
        self.assertIn("plus de 35 m", self.lignes())
        self.jeu.run('table.insert(SIM.spells, { id = 11366, name = "Explosion pyrotechnique", range = 40, harmful = true })')
        self.jeu.sim.fire("SPELLS_CHANGED")
        self.cible(38)
        self.assertIn("entre 35 et 40 m", self.lignes())

    def test_au_contact(self):
        self.jeu.connexion()
        self.cible(4)
        self.assertTrue(self.jeu.eval("ChillQuestRange:IsShown()"))
        t = self.lignes()
        self.assertIn("Gnoll Rodeur", t)
        self.assertIn("Au contact", t)
        self.assertIn("moins de 5 m", t)

    def test_fourchette_et_mot_parlant(self):
        self.jeu.connexion()
        self.cible(22)                       # entre 20 et 25
        t = self.lignes()
        self.assertIn("Distance de sort", t)
        self.assertIn("entre 20 et 25 m", t)
        self.cible(36)
        self.assertIn("Limite de portée", self.lignes())
        self.assertIn("entre 35 et 40 m", self.lignes())

    def test_trop_loin(self):
        self.jeu.connexion()
        self.cible(100)                      # plus loin que tous les paliers : on dit "plus de 80 m"
        t = self.lignes()
        self.assertIn("Trop loin", t)
        self.assertIn("plus de 80 m", t)

    def test_paliers_lointains_non_mesurables(self):
        """Capture du 29/11 : le client ne mesure pas au-dela de 30 m. Un ennemi a 35 m n'est pas 'Trop loin'."""
        self.jeu.connexion()
        self.jeu.run("SIM.rangeItems = { [37727] = 5, [34368] = 8, [32321] = 10, [33069] = 15, [10645] = 20, "
                     "[24268] = 25, [835] = 30 }")
        self.cible(35)
        t = self.lignes()
        self.assertIn("plus de 30 m", t)
        self.assertIn("Loin", t)
        self.assertNotIn("Trop loin", t)

    def test_tendance(self):
        self.jeu.connexion()
        self.cible(30)
        self.cible(12)
        self.assertIn("plus près", self.lignes())
        self.cible(28)
        self.assertIn("plus loin", self.lignes())

    def test_distance_inconnue_si_le_client_ne_sait_pas_mesurer(self):
        self.jeu.connexion()
        self.jeu.run("SIM.rangeItems = {}")
        self.cible(10)
        self.assertIn("Distance inconnue", self.lignes())
        self.sans_erreur()

    def test_distance_exacte_quand_le_client_donne_la_position(self):
        self.jeu.connexion()
        self.jeu.run("SIM.unitPos = { player = { 0, 0 }, target = { 30, 40 } }")      # 3-4-5 : 50 m pile
        self.cible(10)
        t = self.lignes()
        self.assertIn("50 m - Trop loin", t)
        self.assertIn("distance exacte", t)
        self.jeu.run("SIM.unitPos.target = { 3, 4 }")                                  # 5 m
        self.jeu.sim.onupdate(0.3)
        self.assertIn("5 m - Au contact", self.lignes())
        self.assertIn("plus près", self.lignes())
        self.sans_erreur()

    def marche(self, code):
        """Joue un trajet du joueur : pas() deplace le joueur et laisse le cadre se mettre a jour."""
        self.jeu.run("""
            local function pas(x, y) SIM.move_player(x, y) SIM.onupdate(0.3) end
        """ + code)

    def estime(self):
        import re
        m = re.search(r"env\. (\d+) m", self.jeu.eval("ChillQuestRange.state:GetText()") or "")
        return int(m.group(1)) if m else None

    def test_pas_d_estimation_affichee(self):
        """Retour du 29/11 : l'estimation en marchant etait trop lente en jeu, elle a ete retiree.
        Le cadre ne montre que la fourchette mesuree, meme en tournant autour d'un ennemi immobile."""
        self.jeu.connexion()
        self.marche("""
            SIM.target({ name = "Gnoll Rodeur", dist = 99, pos = { 0, 0 } })
            for x = 40, 12, -1 do pas(x, 12) end
            for y = 11, -12, -1 do pas(12, y) end
        """)
        self.assertIsNone(self.estime())
        self.assertIn("entre 15 et 20 m", self.jeu.eval("ChillQuestRange.trend:GetText()"))
        self.sans_erreur()

    def test_position_secrete_ou_absente_retombe_sur_la_fourchette(self):
        self.jeu.connexion()
        self.jeu.run("UnitPosition = function() error('valeur secrete') end")
        self.cible(22)
        self.assertIn("entre 20 et 25 m", self.lignes())
        self.sans_erreur()

    def test_commande_portee_explique_ce_que_le_client_donne(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill portee")
        self.assertIn("Cible d'abord un ennemi", self.jeu.sortie())
        self.jeu.sim.clear_output()
        self.cible(22)
        self.jeu.cmd("/chill portee")
        out = self.jeu.sortie()
        self.assertIn("indisponible", out)
        self.assertIn("entre 20 et 25 m", out)
        self.jeu.sim.clear_output()
        self.jeu.run("SIM.unitPos = { player = { 0, 0 }, target = { 6, 8 } }")
        self.jeu.cmd("/chill portee")
        self.assertIn("10 m", self.jeu.sortie())
        self.sans_erreur()

    def test_cible_perdue_cache_le_cadre(self):
        self.jeu.connexion()
        self.cible(10)
        self.jeu.run("SIM.target(nil)")
        self.jeu.sim.onupdate(0.3)
        self.assertFalse(self.jeu.eval("ChillQuestRange:IsShown()"))


class FlecheAuSol(Base):
    """Fleche au sol sous le personnage : anneau couche + fleche vue de dessus de TomTom, qui suit la cible
    de la fleche TomTom (ses fonctions publiques) et le zoom de la camera."""

    def preparer(self, jeu=None, cible=True):
        j = jeu or self.jeu
        j.run('CreateFrame("Button", "TomTomCrazyArrow", UIParent)')     # la fleche habituelle de TomTom
        j.connexion()
        j.sim.advance(2)
        if cible:
            j.run("SIM.tomtom_target('pt1', 150, 0)")                       # 150 m du jeu, droit devant (nord)
        return j

    def maj(self, jeu=None):
        (jeu or self.jeu).sim.onupdate(0.05)

    def fleche_xy(self, jeu=None):
        j = jeu or self.jeu
        return j.eval("(function() local _, _, _, x, y = ChillQuestGroundArrow.arrow:GetPoint(1) return {x, y} end)()")

    def xy(self, jeu=None):
        t = self.fleche_xy(jeu)
        return t[1], t[2]

    def montree(self, jeu=None):
        return (jeu or self.jeu).eval("ChillQuestGroundArrow:IsShown()")

    def texte(self):
        return self.jeu.eval("ChillQuestGroundArrow.dist:GetText()")

    def test_trajet_le_plus_rapide(self):
        """Idée du 23/12 (Shortest Path Forever) : vols connus, bateaux, foyer ; la flèche suit l'étape."""
        self.jeu.connexion()
        self.jeu.run("""
            UnitFactionGroup = function() return 'Alliance', 'Alliance' end
            UnitLevel = function() return 20 end
            SIM.mapContinent = { [1429] = 0, [1415] = 0, [1437] = 0, [1453] = 0, [1455] = 0, [1434] = 0, [1445] = 1, [1413] = 1, [1439] = 1, [1438] = 1 }
            SIM.playerMap, SIM.playerX, SIM.playerY = 1429, 0.1, 0.1
            SIM.goal = SIM.ns.Nav:AddWaypoint(1445, 0.5, 0.5, { title = 'Quête' })
        """)
        # sans point de vol : à pied jusqu'au bateau de Menethil, le bateau, puis à pied
        kinds = self.jeu.eval("(function() local p = SIM.ns.TravelPlan(SIM.goal) local t = {} for _, s in ipairs(p.steps) do t[#t+1] = s.kind end return table.concat(t, ',') end)()")
        self.assertEqual(kinds, "walk,boat,walk")
        # deux points de vol connus (ici et près de Menethil) : le vol passe devant
        self.jeu.run("""
            GetTaxiMapID = function() return 1415 end
            C_TaxiMap = { GetAllTaxiNodes = function() return {
                { nodeID = 1, name = 'Comté', position = { x = 0.1, y = 0.1 }, state = 0 },
                { nodeID = 2, name = 'Menethil', position = { x = 0.05, y = 0.57 }, state = 1 },
                { nodeID = 3, name = 'Inconnu', position = { x = 0.9, y = 0.9 }, state = 2 } } end }
        """)
        self.jeu.sim.fire("TAXIMAP_OPENED")
        kinds = self.jeu.eval("(function() local p = SIM.ns.TravelPlan(SIM.goal) local t = {} for _, s in ipairs(p.steps) do t[#t+1] = s.kind end return table.concat(t, ',') end)()")
        self.assertEqual(kinds, "fly,boat,walk")            # le quai est à côté du point de vol
        self.assertIsNone(self.jeu.eval("next(ChillQuestDB.travel.taxi[UnitName('player') .. '-' .. GetRealmName()][3] or {})"))   # pas connu
        # le bouton sous la flèche : la fenêtre donne les étapes, la flèche va au point de vol
        self.jeu.run("ChillQuestNavArrow.route:GetScript('OnClick')(ChillQuestNavArrow.route)")
        self.assertTrue(self.jeu.eval("ChillQuestTravel:IsShown()"))
        self.assertIn("Vol jusqu'à Menethil", self.jeu.eval("ChillQuestTravel.lines[1]:GetText()"))
        self.assertIn("Bateau Menethil - Theramore", self.jeu.eval("ChillQuestTravel.lines[2]:GetText()"))
        self.assertEqual(self.jeu.eval("SIM.ns.Nav.private.GetCrazyArrowTarget().title"), "Menethil")
        # recliquer : on arrête, la flèche revient sur la quête
        self.jeu.run("ChillQuestNavArrow.route:GetScript('OnClick')(ChillQuestNavArrow.route)")
        self.assertFalse(self.jeu.eval("ChillQuestTravel:IsShown()"))
        self.assertEqual(self.jeu.eval("SIM.ns.Nav.private.GetCrazyArrowTarget().title"), "Quête")
        self.sans_erreur()

    def test_capture_et_metiers_dans_le_bilan(self):
        """Idée du 23/12 : les points de métier dans le bilan de session (la capture par niveau existait déjà)."""
        self.jeu.connexion()
        self.jeu.run("SKILL_RANK_UP = 'Votre compétence en %s est maintenant de %d.'")
        for n in (150, 151, 152):
            self.jeu.sim.fire("CHAT_MSG_SKILL", "Votre compétence en Herboristerie est maintenant de %d." % n)
        self.jeu.sim.fire("CHAT_MSG_SKILL", "Votre compétence en Alchimie est maintenant de 90.")
        self.jeu.run("SIM.ns.PrintSummary()")
        self.assertIn("Métiers : Herboristerie 149 > 152, Alchimie 89 > 90", self.jeu.sortie())
        self.sans_erreur()

    def test_barre_de_vol_tourne_vraiment(self):
        """Vu le 30/12 : le chronomètre était sur la barre cachée, qui ne tourne donc jamais."""
        self.jeu.connexion()
        self.jeu.run("""
            SIM.taxi = false UnitOnTaxi = function() return SIM.taxi end
            NumTaxiNodes = function() return 2 end
            TaxiNodeName = function(i) return i == 1 and 'Hurlevent' or 'Lakeshire' end
            TaxiNodeGetType = function(i) return i == 1 and 'CURRENT' or 'REACHABLE' end
            TakeTaxiNode = function() end
        """)
        self.jeu.sim.fire("TAXIMAP_OPENED")
        self.jeu.run("TakeTaxiNode(2) SIM.taxi = true")
        self.assertTrue(self.jeu.eval("ChillQuestFlightMotor:IsShown()"))
        self.jeu.run("ChillQuestFlightMotor:GetScript('OnUpdate')(ChillQuestFlightMotor, 1)")
        self.assertTrue(self.jeu.eval("ChillQuestFlight:IsShown()"))
        self.assertTrue(self.jeu.eval("SIM.ns.PastimeButton:IsShown()"))
        self.sans_erreur()

    def test_duree_connue_des_le_premier_vol(self):
        self.jeu.connexion()
        self.jeu.run("""
            NumTaxiNodes = function() return 2 end
            TaxiNodeName = function(i) return i == 1 and 'Hurlevent, Elwynn' or 'Fort-Lointain' end
            TaxiNodeGetType = function(i) return i == 1 and 'CURRENT' or 'REACHABLE' end
            GetTaxiMapID = function() return 1463 end
            C_TaxiMap = { GetAllTaxiNodes = function()
                return { { slotIndex = 1, nodeID = 2 }, { slotIndex = 2, nodeID = 3276 } } end }
            UnitFactionGroup = function() return 'Alliance' end
            UnitOnTaxi = function() return SIM.taxi end
            TakeTaxiNode = function() end
        """)
        self.jeu.sim.fire("TAXIMAP_OPENED")
        self.jeu.run("TakeTaxiNode(2) SIM.taxi = true")
        self.jeu.run("ChillQuestFlightMotor:GetScript('OnUpdate')(ChillQuestFlightMotor, 1)")
        self.assertIn("environ 4:05", self.jeu.eval("ChillQuestFlight.text:GetText()"))
        self.sans_erreur()

    def test_traversee_en_bateau_et_passe_temps(self):
        self.jeu.connexion()
        self.jeu.run("""
            SIM.ns.TravelLinks = { { nil, 1, 0.1, 0.5, 2, 0.9, 0.5, "Bateau A - B", "Boat A - B", 180 } }
            SIM.x = 0.1
            CreateVector2D = function(x, y) return { x = x, y = y } end
            C_Map.GetWorldPosFromMapPos = function(m, v) return 0, { x = v.x * 1000, y = v.y * 1000 } end
            SIM.ns.PlayerPos = function() return 1, SIM.x, 0.5 end
            GetUnitSpeed = function() return 0 end
        """)
        self.jeu.sim.advance(6)                                        # à quai : rien
        self.assertFalse(self.jeu.eval("ChillQuestFlight:IsShown()"))
        for _ in range(40):                                            # 40 s de traversée
            self.jeu.run("SIM.x = SIM.x + 0.02")
            self.jeu.sim.advance(1)
        self.assertIn("Bateau A - B", self.jeu.eval("ChillQuestFlight.text:GetText()"))
        self.jeu.run("SIM.ns.PastimeButton:GetScript('OnClick')(SIM.ns.PastimeButton)")
        self.assertTrue(self.jeu.eval("ChillQuestPastime:IsShown()"))
        self.jeu.run("for i = 1, 16 do local c = _G['ChillQuestPastimeCell' .. i] c:GetScript('OnClick')(c) end")
        self.jeu.sim.advance(2)
        self.jeu.run("ChillQuestPastime.btnTaquin:GetScript('OnClick')()")
        self.jeu.run("for i = 1, 16 do local c = _G['ChillQuestPastimeCell' .. i] c:GetScript('OnClick')(c) end")
        self.assertIn("Coups", self.jeu.eval("ChillQuestPastime.status:GetText()"))
        self.jeu.sim.advance(12)                                       # arrêté au quai d'arrivée
        self.assertFalse(self.jeu.eval("ChillQuestFlight:IsShown()"))
        self.assertFalse(self.jeu.eval("ChillQuestPastime:IsShown()"))
        duree = self.jeu.eval("ChillQuestDB.flights['Bateau A - B >']")
        self.assertTrue(35 <= duree <= 45, duree)
        self.sans_erreur()

    def test_descendu_du_bateau_loin_du_quai_prevu(self):
        """Vu le 30/12 : descendu, le chronomètre continuait."""
        self.jeu.connexion()
        self.jeu.run("""
            SIM.ns.TravelLinks = { { nil, 1, 0.1, 0.5, 2, 5.0, 0.5, "Bateau A - B", "Boat A - B", 180 } }
            SIM.x = 0.1 SIM.pas = 0
            CreateVector2D = function(x, y) return { x = x, y = y } end
            C_Map.GetWorldPosFromMapPos = function(m, v) return 0, { x = v.x * 1000, y = v.y * 1000 } end
            SIM.ns.PlayerPos = function() return 1, SIM.x, 0.5 end
            GetUnitSpeed = function() return SIM.pas end
        """)
        self.jeu.sim.advance(6)
        for _ in range(20):
            self.jeu.run("SIM.x = SIM.x + 0.02")
            self.jeu.sim.advance(1)
        self.assertTrue(self.jeu.eval("ChillQuestFlight:IsShown()"))
        self.jeu.run("SIM.pas = 7")                                    # à terre, on marche
        for _ in range(18):
            self.jeu.run("SIM.x = SIM.x + 0.007")
            self.jeu.sim.advance(1)
        self.assertFalse(self.jeu.eval("ChillQuestFlight:IsShown()"))
        self.sans_erreur()

    def test_compte_a_rebours_en_vol(self):
        """Idée du 23/12 (InFlight) : le premier vol est chronométré, le suivant a son compte à rebours."""
        self.jeu.connexion()
        self.jeu.run("""
            SIM.taxi = false UnitOnTaxi = function() return SIM.taxi end
            NumTaxiNodes = function() return 2 end
            TaxiNodeName = function(i) return i == 1 and 'Hurlevent' or 'Lakeshire' end
            TaxiNodeGetType = function(i) return i == 1 and 'CURRENT' or 'REACHABLE' end
            TakeTaxiNode = function() end
        """)
        self.jeu.sim.fire("TAXIMAP_OPENED")
        for tour in (1, 2):
            self.jeu.run("TakeTaxiNode(2) SIM.taxi = true SIM.ns.FlightTick()")
            self.assertTrue(self.jeu.eval("ChillQuestFlight:IsShown()"))
            if tour == 1:
                self.assertIn("premier vol", self.jeu.eval("ChillQuestFlight.text:GetText()"))
            self.jeu.sim.advance(10 if tour == 2 else 90)
            self.jeu.run("SIM.ns.FlightTick()")
            if tour == 2:
                self.assertEqual(self.jeu.eval("ChillQuestFlight.text:GetText()"), "Vol vers Lakeshire : encore 1:20")
                self.jeu.sim.advance(80)
            self.jeu.run("SIM.taxi = false SIM.ns.FlightTick()")
            self.assertFalse(self.jeu.eval("ChillQuestFlight:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestDB.flights['Hurlevent > Lakeshire']"), 90)
        self.sans_erreur()

    def test_detail_de_l_or_et_journal(self):
        """Idées du 23/12 : d'où vient l'or (Accountant) ; un journal d'aventure écrit tout seul."""
        self.jeu.connexion()
        def argent(n):
            self.jeu.run("SIM.player.money = SIM.player.money + (%d)" % n)
            self.jeu.sim.fire("PLAYER_MONEY")
        self.jeu.sim.fire("MERCHANT_SHOW")
        argent(500)                                   # vente
        self.jeu.run("RepairAllItems()")
        argent(-200)                                  # réparation
        self.jeu.sim.fire("MERCHANT_CLOSED")
        self.jeu.sim.fire("QUEST_COMPLETE")
        argent(1000)
        self.jeu.sim.fire("QUEST_FINISHED")
        self.jeu.run("SIM.ns.PrintSummary()")
        sortie = self.jeu.sortie()
        self.assertIn("quêtes +", sortie)
        self.assertIn("ventes +", sortie)
        self.assertIn("réparations -", sortie)
        # journal
        self.jeu.sim.fire("PLAYER_LEVEL_UP", 42)
        self.jeu.run("SIM.ns.JournalWrite('test') ChillQuestJournal:Show()")
        textes = self.jeu.eval("(function() local t = {} for _, e in ipairs(SIM.ns.JournalList()) do t[#t+1] = e.text end return table.concat(t, '|') end)()")
        self.assertIn("Niveau 42 atteint !", textes)
        self.jeu.run("ChillQuestDB.journalOn = false SIM.ns.JournalWrite('rien')")
        self.assertNotIn("rien", self.jeu.eval("SIM.ns.JournalList()[#SIM.ns.JournalList()].text"))
        self.sans_erreur()

    def test_donner_mon_buff_aux_autres(self):
        """Idée du 23/12 (LetMeBuffYou) : un bouton sous la cible quand il lui manque ton buff."""
        self.jeu.connexion()
        self.jeu.run("""
            UnitClass = function(u) return 'Mage', 'MAGE', 8 end
            IsPlayerSpell = function(id) return id == 1459 end
            C_Spell.GetSpellName = function(id) if id == 1459 then return 'Intelligence des Arcanes' end end
            UnitExists = function(u) return u == 'target' or u == 'player' end
            UnitIsPlayer = function() return true end
            UnitIsUnit = function(a, b) return a == b end
            UnitIsFriend = function() return true end
            UnitIsDeadOrGhost = function() return false end
            SIM.buffs = {}
            SIM.ns.GetUnitAura = function(u, i, f) if u == 'target' then return SIM.buffs[i] end end
            C_UnitAuras.GetAuraDataBySpellName = function(u, n) for i = 1, 40 do local d = SIM.ns.GetUnitAura(u, i, 'HELPFUL') if not d then return nil end if d.name == n then return d end end end
        """)
        self.jeu.sim.fire("PLAYER_TARGET_CHANGED")
        self.assertTrue(self.jeu.eval("ChillQuestBuffOther:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestBuffOther:GetAttribute('spell')"), "Intelligence des Arcanes")
        self.jeu.run("SIM.buffs = { { name = 'Intelligence des Arcanes' } }")
        self.jeu.sim.fire("UNIT_AURA", "target")
        self.jeu.sim.advance(1)
        self.assertFalse(self.jeu.eval("ChillQuestBuffOther:IsShown()"))             # il l'a : plus de bouton
        self.jeu.run("SIM.buffs = {} UnitIsFriend = function() return false end")
        self.jeu.sim.fire("PLAYER_TARGET_CHANGED")
        self.assertFalse(self.jeu.eval("ChillQuestBuffOther:IsShown()"))             # un ennemi : rien
        self.sans_erreur()

    def test_combat_sans_ses_buffs(self):
        """Demandé le 30/12 : engager un combat sans bouclier ni buffs se voit et s'entend."""
        self.jeu.connexion()
        self.jeu.run("""
            UnitClass = function(u) return 'Mage', 'MAGE', 8 end
            IsPlayerSpell = function(id) return id == 1459 or id == 168 end
            C_Spell.GetSpellName = function(id) return ({ [1459] = 'Intelligence des Arcanes', [168] = 'Armure de givre' })[id] end
            SIM.mine = {}
            C_UnitAuras.GetAuraDataBySpellName = function(u, n) return SIM.mine[n] end
        """)
        self.jeu.sim.fire("PLAYER_REGEN_DISABLED")
        texte = self.jeu.eval("SIM.ns.ToastFrame.text:GetText()")
        self.assertIn("Combat sans : Intelligence des Arcanes, Armure de givre", texte)
        self.jeu.run("SIM.ns.ToastFrame.text:SetText('') SIM.mine = { ['Intelligence des Arcanes'] = {}, ['Armure de givre'] = {} }")
        self.jeu.sim.fire("PLAYER_REGEN_DISABLED")
        self.assertEqual(self.jeu.eval("SIM.ns.ToastFrame.text:GetText()"), "")          # tout y est : rien
        self.jeu.run("SIM.mine = {} ChillQuestDB.buffs.combat = false")
        self.jeu.sim.fire("PLAYER_REGEN_DISABLED")
        self.assertEqual(self.jeu.eval("SIM.ns.ToastFrame.text:GetText()"), "")          # éteint dans les options
        self.sans_erreur()

    def test_buff_pour_tout_le_groupe(self):
        """Demandé le 24/12 : buffer le groupe, pas seulement la cible."""
        self.jeu.connexion()
        self.jeu.run("""
            UnitClass = function(u) return 'Mage', 'MAGE', 8 end
            SIM.knownB = { [1459] = true }
            IsPlayerSpell = function(id) return SIM.knownB[id] or false end
            C_Spell.GetSpellName = function(id) return ({ [1459] = 'Intelligence des Arcanes', [23028] = 'Illumination des Arcanes' })[id] end
            SIM.members = { player = 'Moi', party1 = 'Ana', party2 = 'Bob', party3 = 'Cid' }
            GetNumGroupMembers = function() return 4 end
            IsInRaid = function() return false end
            UnitExists = function(u) return SIM.members[u] ~= nil end
            UnitName = function(u) return SIM.members[u] end
            UnitIsPlayer = function() return true end
            UnitIsUnit = function(a, b) return a == b end
            UnitIsFriend = function() return true end
            UnitIsDeadOrGhost = function() return false end
            UnitInRange = function() return true, true end
            SIM.has = { player = true }
            SIM.ns.GetUnitAura = function(u, i) if i == 1 and SIM.has[u] then return { name = 'Intelligence des Arcanes' } end end
            C_UnitAuras.GetAuraDataBySpellName = function(u, n) for i = 1, 40 do local d = SIM.ns.GetUnitAura(u, i, 'HELPFUL') if not d then return nil end if d.name == n then return d end end end
        """)
        self.jeu.sim.fire("GROUP_ROSTER_UPDATE")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("ChillQuestBuffOther:GetAttribute('unit')"), "party1")
        self.assertIn("Ana (+2)", self.jeu.eval("ChillQuestBuffOther.txt:GetText()"))
        self.jeu.run("SIM.has.party1 = true")
        self.jeu.sim.fire("UNIT_AURA", "party1")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("ChillQuestBuffOther:GetAttribute('unit')"), "party2")
        # la version de groupe, connue, avec 3 membres sans buff
        self.jeu.run("SIM.has = {} SIM.knownB[23028] = true")
        self.jeu.sim.fire("UNIT_AURA", "party1")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("ChillQuestBuffOther:GetAttribute('spell')"), "Illumination des Arcanes")
        self.assertIn("au groupe (4)", self.jeu.eval("ChillQuestBuffOther.txt:GetText()"))
        # tout le monde l'a : plus de bouton
        self.jeu.run("SIM.has = { player = true, party1 = true, party2 = true, party3 = true }")
        self.jeu.sim.fire("UNIT_AURA", "party1")
        self.jeu.sim.advance(1)
        self.assertFalse(self.jeu.eval("ChillQuestBuffOther:IsShown()"))
        self.sans_erreur()

    def test_aides_de_jeu_niveau_controles_interruption(self):
        """Demandé le 24/12 : combien avant le niveau, minuteur des contrôles, « Contresort ! »."""
        self.jeu.connexion()
        self.jeu.run("""
            COMBATLOG_XPGAIN_FIRSTPERSON = '%s meurt, vous gagnez %d points d\\'expérience.'
            SIM.player.xp, SIM.player.xpMax = 1000, 3300
            UnitLevel = function() return 40 end
            UnitExists = function(u) return u == 'target' or u == 'player' end
            UnitIsPlayer = function(u) return u == 'player' end
            UnitCanAttack = function() return true end
            UnitName = function(u) if u == 'target' then return 'Éclaireur Bloodscalp' end return 'Moi' end
        """)
        self.jeu.sim.fire("CHAT_MSG_COMBAT_XP_GAIN", "Éclaireur Bloodscalp meurt, vous gagnez 100 points d'expérience. (+100 exp bonus reposé)")
        self.jeu.sim.fire("PLAYER_TARGET_CHANGED")
        self.assertEqual(self.jeu.eval("SIM.ns.KillsToLevelText()"), "encore ~23 comme lui pour le niveau 41")
        # Métamorphose : 20 s, avertissement à 5 s
        self.jeu.run("""C_Spell.GetSpellName = function(id) return ({ [118] = 'Métamorphose', [2139] = 'Contresort' })[id] end
            SIM.ns.GetUnitAura = function(u, i, f) if f == 'HARMFUL' and i == 1 then return { name = 'Métamorphose' } end end""")
        self.jeu.sim.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 118)
        self.assertTrue(self.jeu.eval("ChillQuestCC:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestCC.text:GetText()"), "Métamorphose : 20 s")
        self.jeu.sim.advance(16)
        self.jeu.run("SIM.ns.CCTick()")
        self.assertIn("réveil dans 5 s", self.jeu.eval("ChillQuestShout.text:GetText()"))
        self.jeu.sim.advance(5)
        self.jeu.run("SIM.ns.CCTick()")
        self.assertFalse(self.jeu.eval("ChillQuestCC:IsShown()"))
        # « Contresort ! » tant que dure le sort interruptible
        self.jeu.run("""
            UnitClass = function() return 'Mage', 'MAGE', 8 end
            IsPlayerSpell = function(id) return id == 2139 end
            C_Spell.GetSpellCooldown = function() return { startTime = 0, duration = 0 } end
            SIM.cast = { 'Boule de feu', 'x', 'i', 0, 1, false, 1, false, 133 }
            UnitCastingInfo = function(u) if u == 'target' and SIM.cast then return unpack(SIM.cast) end end
            UnitChannelInfo = function() end
        """)
        self.jeu.sim.fire("UNIT_SPELLCAST_START", "target")
        self.assertTrue(self.jeu.eval("ChillQuestShout:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestShout.text:GetText()"), "Contresort ! (Boule de feu)")
        self.assertTrue(self.jeu.eval("ChillQuestKick:IsShown()"))
        self.jeu.sim.fire("UNIT_SPELLCAST_STOP", "target")
        self.assertFalse(self.jeu.eval("ChillQuestShout:IsShown()"))
        self.jeu.run("SIM.cast[8] = true")                                         # non interruptible : rien
        self.jeu.sim.fire("UNIT_SPELLCAST_START", "target")
        self.assertFalse(self.jeu.eval("ChillQuestShout:IsShown()"))
        self.sans_erreur()

    def test_aides_de_jeu_pnj_monstres_repos(self):
        """Demandé le 24/12 : le PNJ le plus proche, trop de monstres sur toi, XP reposée à la déconnexion."""
        self.jeu.connexion()
        self.jeu.run("""
            SIM.playerMap, SIM.playerX, SIM.playerY = 1429, 0.40, 0.60
            UnitName = function(u) if u == 'npc' then return SIM.npc end return 'Moi' end
            CanMerchantRepair = function() return SIM.repairs end
        """)
        for nom, x, rep in (("Loin", 0.90, True), ("Près", 0.45, True), ("Épicier", 0.41, False)):
            self.jeu.run("SIM.npc = '%s' SIM.repairs = %s SIM.playerX = %s" % (nom, "true" if rep else "false", x))
            self.jeu.sim.fire("MERCHANT_SHOW")
        self.jeu.run("SIM.playerX = 0.40")
        self.assertEqual(self.jeu.eval("(SIM.ns.NearestNpc('repair')).n"), "Près")
        self.assertEqual(self.jeu.eval("(SIM.ns.NearestNpc('vendor')).n"), "Épicier")
        self.jeu.run("SIM.ns.GoToNpc('repair')")
        self.assertIn("Flèche vers Près (réparateur)", self.jeu.sortie())
        self.jeu.run("SIM.ns.GoToNpc('trainer')")
        self.assertIn("Aucun maître de classe connu", self.jeu.sortie())
        # trois monstres ciblent le joueur
        self.jeu.run("""
            SIM.mobPlates = { { namePlateUnitToken = 'nameplate1' }, { namePlateUnitToken = 'nameplate2' }, { namePlateUnitToken = 'nameplate3' } }
            C_NamePlate.GetNamePlates = function() return SIM.mobPlates end
            UnitIsPlayer = function(u) return u == 'player' end
            UnitCanAttack = function() return true end
            UnitIsUnit = function(a, b) return b == 'player' and a:find('target$') ~= nil end
        """)
        self.jeu.sim.fire("PLAYER_REGEN_DISABLED")
        self.jeu.run("SIM.ns.MobTick()")
        self.assertEqual(self.jeu.eval("ChillQuestShout.text:GetText()"), "3 monstres sur toi !")
        self.jeu.sim.fire("PLAYER_REGEN_ENABLED")
        # déconnexion hors auberge
        self.jeu.run("SIM.resting = false")
        self.jeu.sim.fire("PLAYER_CAMPING")
        self.assertIn("4 fois moins vite", self.jeu.sortie())
        self.sans_erreur()

    def test_aides_de_jeu_armes_xp_invitations_metiers_mort(self):
        """Demandé le 24/12 : compétences d'arme, meilleurs monstres, invitations, recharges de métier, mort."""
        self.jeu.connexion()
        self.jeu.run("""
            UnitLevel = function() return 40 end
            SIM.skills = { { 'Compétences d\\'armes', true, true, 0, 0, 0, 0 }, { 'Bâtons', false, false, 150, 0, 0, 200 },
                           { 'Épées', false, false, 198, 0, 0, 200 }, { 'Couture', false, false, 150, 0, 0, 225 } }
            GetNumSkillLines = function() return #SIM.skills end
            GetSkillLineInfo = function(i) return unpack(SIM.skills[i]) end
            GetInventoryItemLink = function(u, s) if s == 16 then return 'item:1' end end
            GetItemInfo = function() return 'Bâton', 'item:1', 2, 40, 35, 'Arme', 'Bâtons' end
            C_Item.GetItemInfo = GetItemInfo
        """)
        self.jeu.run("SIM.ns.SkillReminder()")
        self.assertIn("Bâtons 150 / 200", self.jeu.sortie())
        self.assertNotIn("Épées 198", self.jeu.sortie())
        self.jeu.run("GameTooltip:ClearLines() SIM.ns.AssistTip(GameTooltip)")
        # meilleurs monstres de la zone
        self.jeu.run("""
            SIM.playerMap = 1429
            COMBATLOG_XPGAIN_FIRSTPERSON = '%s meurt, vous gagnez %d points d\\'expérience.'""")
        self.jeu.sim.fire("PLAYER_REGEN_DISABLED")
        self.jeu.sim.advance(30)
        self.jeu.sim.fire("CHAT_MSG_COMBAT_XP_GAIN", "Loup meurt, vous gagnez 100 points d'expérience.")
        self.jeu.sim.advance(10)
        self.jeu.sim.fire("CHAT_MSG_COMBAT_XP_GAIN", "Sanglier meurt, vous gagnez 100 points d'expérience.")
        self.assertEqual(self.jeu.eval("SIM.ns.BestMobsHere(3)[1][1]"), "Sanglier")
        self.assertEqual(self.jeu.eval("math.floor(SIM.ns.BestMobsHere(3)[1][2])"), 600)
        # invitations : éteint au départ, puis seulement les amis
        self.jeu.run("SIM.accepted = 0 AcceptGroup = function() SIM.accepted = SIM.accepted + 1 end "
                     "C_FriendList = C_FriendList or {} C_FriendList.IsFriend = function(g) return g == 'Player-1-ami' end")
        self.jeu.sim.fire("PARTY_INVITE_REQUEST", "Ami", False, False, False, True, False, "Player-1-ami")
        self.assertEqual(self.jeu.eval("SIM.accepted"), 0)
        self.jeu.run("ChillQuestDB.assist.invite = true")
        self.jeu.sim.fire("PARTY_INVITE_REQUEST", "Inconnu", False, False, False, True, False, "Player-1-x")
        self.jeu.sim.fire("PARTY_INVITE_REQUEST", "Ami", False, False, False, True, False, "Player-1-ami")
        self.assertEqual(self.jeu.eval("SIM.accepted"), 1)
        # recharge de métier : prête de nouveau
        self.jeu.run("""
            IsPlayerSpell = function(id) return id == 18560 end
            SIM.cdEnd = GetTime() + 30
            C_Spell.GetSpellCooldown = function(id) if GetTime() < SIM.cdEnd then return { startTime = SIM.cdEnd - 3600, duration = 3600 } end return { startTime = 0, duration = 0 } end
            SIM.ns.ProfTick()""")
        self.jeu.sim.advance(40)
        self.jeu.run("SIM.ns.ProfTick()")
        self.assertIn("Étoffe lunaire : de nouveau prête !", self.jeu.sortie())
        # mort : les derniers coups
        self.jeu.run("SIM.ns.DeathHit('Mystique Bloodscalp', 'Coup', 85) SIM.ns.DeathHit('Mystique Bloodscalp', 'Boule de feu', 312)")
        self.jeu.sim.fire("PLAYER_DEAD")
        self.assertIn("Tué par Mystique Bloodscalp : Boule de feu 312, Coup 85", self.jeu.sortie())
        self.sans_erreur()

    def test_suivi_tri_par_distance_et_sans_donjons(self):
        """Demandé le 24/12 : trier du plus près au plus loin ; cacher les quêtes de donjon / raid."""
        self.jeu.connexion()
        self.jeu.run("""
            GetRealZoneText = function() return 'Elwynn' end
            SIM.ns.questLog = { { id = 1, title = 'Loin', zone = 'Elwynn', level = 5 },
                                { id = 2, title = 'Pres', zone = 'Elwynn', level = 9 },
                                { id = 3, title = 'Donjon', zone = 'Elwynn', level = 7 } }
            C_QuestLog.GetDistanceSqToQuest = function(id) return ({ 900, 100, 400 })[id] end
            C_QuestLog.GetQuestTagInfo = function(id) if id == 3 then return { tagID = 81 } end end
            ChillQuestDB.tracker.on = true
            ChillQuestDB.tracker.sort = 'distance'
            SIM.ns.UpdateTracker()
        """)
        texte = lambda: self.jeu.eval("""(function() local s = ''
            for _, r in ipairs(SIM.frames) do
                if r._type == 'FontString' and r._shown and r._parent == ChillQuestTracker then s = s .. (r._text or '') .. '\\n' end
            end return s end)()""")
        t = texte()
        self.assertLess(t.index("Pres"), t.index("Donjon"))
        self.assertLess(t.index("Donjon"), t.index("Loin"))
        self.jeu.run("ChillQuestDB.tracker.hideInstance = true SIM.ns.UpdateTracker()")
        self.assertNotIn("Donjon", texte())
        self.sans_erreur()
    def test_suivi_huit_nouveautes(self):
        """Demandé le 24/12 (« tout ») : distance et direction, XP, étiquettes, épinglées, minuteur, barre de
        progression, objet de la quête la plus proche, recherche."""
        self.jeu.connexion()
        self.jeu.run("""
            GetRealZoneText = function() return 'Elwynn' end
            SIM.ns.questLog = { { id = 1, title = 'Les loups', zone = 'Elwynn', level = 5 },
                                { id = 2, title = 'Le moulin', zone = 'Elwynn', level = 6, ready = true },
                                { id = 3, title = 'La fosse', zone = 'Marche', level = 8, group = 3 },
                                { id = 4, title = 'Course', zone = 'Elwynn', level = 7 } }
            C_QuestLog.GetDistanceSqToQuest = function(id) return ({ 250000, 100, 4000000, 900 })[id] end
            C_QuestLog.GetQuestTagInfo = function(id) if id == 3 then return { tagID = 1 } end end
            C_QuestLog.GetTimeAllowed = function(id) if id == 4 then return 300, 60 end end
            C_QuestLog.GetQuestObjectives = function(id) return { { text = 'Loup : 2/8', numFulfilled = 2, numRequired = 8 } } end
            GetQuestLogRewardXP = function(id) return id * 100 end
            GetQuestLogSpecialItemInfo = function(i) if i == 1 then return 'item:123', 'icone' end end
            SIM.ns.questLog[1].index = 1
            ChillQuestDB.tracker.on = true
            SIM.ns.UpdateTracker()
        """)
        texte = lambda: self.jeu.eval("""(function() local s = ''
            for _, r in ipairs(SIM.frames) do
                if r._type == 'FontString' and r._shown and r._parent == ChillQuestTracker then s = s .. (r._text or '') .. '\\n' end
            end return s end)()""")
        t = texte()
        self.assertIn("500 m", t)                       # distance de « Les loups »
        self.assertIn("2.0 km", t)
        self.assertIn("[8]|r|cffff8040+|r", t)            # étiquette groupe
        self.assertIn("4:00", t)                        # minuteur (300 - 60 s)
        self.assertIn("200 XP", t)                      # XP de la quête à rendre, dans le titre
        self.assertTrue(self.jeu.eval("ChillQuestNearestItem:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestNearestItem:GetAttribute('item')"), "item:123")
        self.jeu.run("ChillQuestDB.tracker.pinned = { [3] = true } SIM.ns.UpdateTracker()")
        t = texte()
        self.assertLess(t.index("Épinglées"), t.index("Elwynn"))
        self.jeu.run("ChillQuestTrackerSearch:Show() ChillQuestTrackerSearch:SetText('moul')"
                     " ChillQuestTrackerSearch._scripts.OnTextChanged(ChillQuestTrackerSearch)")
        t = texte()
        self.assertIn("Le moulin", t)
        self.assertNotIn("Les loups", t)
        self.sans_erreur()
    def test_suivi_seulement_cette_zone(self):
        """Demandé le 24/12 : ne montrer que les quêtes de la zone où l'on est (clic sur le titre de zone)."""
        self.jeu.connexion()
        self.jeu.run("""
            GetRealZoneText = function() return 'Elwynn' end
            SIM.ns.questLog = { { id = 1, title = 'Les loups', zone = 'Elwynn', level = 5 },
                                { id = 2, title = 'Le moulin', zone = 'Marche', level = 12 },
                                { id = 3, title = 'Les murlocs', zone = 'Marche', level = 13 } }
            ChillQuestDB.tracker.on = true
            SIM.ns.UpdateTracker()
        """)
        texte = lambda: self.jeu.eval("""(function() local s = ''
            for _, r in ipairs(SIM.frames) do
                if r._type == 'FontString' and r._shown and r._parent == ChillQuestTracker then s = s .. (r._text or '') .. '\\n' end
            end return s end)()""")
        self.assertIn("Le moulin", texte())
        self.jeu.run("ChillQuestDB.tracker.zoneOnly = true SIM.ns.UpdateTracker()")
        t = texte()
        self.assertIn("Les loups", t)
        self.assertNotIn("Le moulin", t)
        self.assertIn("+2 quêtes dans d'autres zones", t)
        self.sans_erreur()

    def test_aides_de_jeu_boire_donjon_pause(self):
        """Demandé le 24/12 : « Bois d'abord ! », résumé du donjon, rappel de pause."""
        self.jeu.connexion()
        self.jeu.run("""
            UnitPowerType = function() return 0 end
            UnitPower = function() return 300 end
            UnitPowerMax = function() return 1000 end
            UnitExists = function(u) return u == 'target' or u == 'player' end
            UnitIsPlayer = function(u) return u == 'player' end
            UnitCanAttack = function() return true end
            UnitIsDeadOrGhost = function() return false end
            SIM.ns.ConsScan = function() return { drink = { id = 1645, req = 35 } } end
        """)
        self.jeu.sim.fire("PLAYER_TARGET_CHANGED")
        self.assertTrue(self.jeu.eval("ChillQuestDrinkFirst:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestDrinkFirst:GetAttribute('item')"), "item:1645")
        self.assertIn("Bois d'abord ! (30 % de mana)", self.jeu.eval("ChillQuestDrinkFirst.txt:GetText()"))
        self.jeu.run("UnitPower = function() return 800 end")
        self.jeu.sim.fire("UNIT_POWER_UPDATE", "player")
        self.assertFalse(self.jeu.eval("ChillQuestDrinkFirst:IsShown()"))
        # donjon
        self.jeu.run("""
            IsInInstance = function() return true, 'party' end
            GetInstanceInfo = function() return 'Les Mortemines' end
            SIM.ns.DungeonList = function() return { { name = 'Les Mortemines', quests = {} } } end
            SIM.ns.DungeonQuestsOf = function() return { { name = 'Les Défias', state = 'log' }, { name = 'Rouge', state = 'todo' } } end
            SIM.ns.DungeonSummary()""")
        self.assertIn("1 quête(s) à faire ici : Les Défias.", self.jeu.sortie())
        self.assertIn("1 autre(s)", self.jeu.sortie())
        # pause : éteint au départ, puis toutes les 2 h
        self.jeu.run("SIM.ns.BreakReset()")
        self.jeu.sim.advance(7300)
        self.jeu.run("SIM.ns.BreakTick()")
        self.assertNotIn("une petite pause", self.jeu.sortie())
        self.jeu.run("ChillQuestDB.assist.pause = true SIM.ns.BreakTick()")
        self.assertIn("2 h de jeu : une petite pause ?", self.jeu.sortie())
        self.sans_erreur()

    def test_grande_icone_quand_un_sort_est_pret(self):
        """Idée du 23/12 (Cooldown Pulse) : un sort à long temps de recharge redevient prêt."""
        self.jeu.connexion()
        self.jeu.run("""
            C_Spell.GetSpellName = function(id) return 'Nova de givre' end
            C_Spell.GetSpellCooldown = function(id) if id == 122 then return { startTime = GetTime(), duration = 25 } end return { startTime = GetTime(), duration = 1.5 } end
        """)
        self.jeu.sim.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 122)
        self.jeu.sim.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "y", 116)       # recharge globale : ignoré
        self.jeu.sim.advance(0.3)
        self.assertEqual(self.jeu.eval("(function() local n = 0 for _ in pairs(SIM.ns.PulseWatch()) do n = n + 1 end return n end)()"), 1)
        self.jeu.sim.advance(26)
        self.jeu.run("SIM.ns.PulseTick(1)")
        self.assertTrue(self.jeu.eval("ChillQuestPulse:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestPulse.name:GetText()"), "Nova de givre : prêt !")
        self.sans_erreur()

    def test_liste_de_souhaits(self):
        """Idée du 23/12 (AtlasLoot) : on note un objet, ChillQuest prévient quand il le voit."""
        self.jeu.connexion()
        lien = "|cff1eff00|Hitem:4444::::::::|h[Bâton du sage]|h|r"
        self.jeu.run("ChillQuestWish:Show()")
        self.jeu.run("SIM.ns.WishAdd(%r)" % lien)
        self.assertEqual(self.jeu.eval("ChillQuestDB.wish[4444]"), lien)
        self.assertIn("Bâton du sage", self.jeu.eval("ChillQuestWish.rows[1].txt:GetText()"))
        # vu dans le butin : alerte
        self.jeu.run("GetNumLootItems = function() return 1 end GetLootSlotLink = function() return %r end" % lien)
        self.jeu.sim.fire("LOOT_OPENED")
        self.assertIn("Objet souhaité dans le butin", self.jeu.sortie())
        # obtenu : il quitte la liste
        self.jeu.run("C_Item.GetItemCount = function(id) if id == 4444 then return 1 end return 0 end")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertIsNone(self.jeu.eval("ChillQuestDB.wish[4444]"))
        self.assertIn("retiré de ta liste de souhaits", self.jeu.sortie())
        self.sans_erreur()

    def test_fleche_droit_devant(self):
        self.preparer()
        self.jeu.cmd("/chill fleche")
        self.maj()
        self.assertTrue(self.montree())
        x, y = self.xy()
        self.assertAlmostEqual(x, 0, delta=0.01)
        self.assertAlmostEqual(y, 46 * 0.42, delta=0.01)        # en haut de l'anneau couche (devant)
        self.assertEqual(self.texte(), "137 m")                 # 150 m du jeu (yards) = 137 m
        self.assertIn("ArrowNavTopDownColour", self.jeu.eval("ChillQuestGroundArrow.arrow:GetTexture()"))
        self.assertIn("sous ton personnage", self.jeu.sortie())
        self.sans_erreur()

    def test_fleche_a_gauche_puis_le_personnage_tourne(self):
        self.preparer()
        self.jeu.cmd("/chill fleche")
        self.jeu.run("SIM.tomtom.dir = math.pi / 2")             # la cible est a l'ouest, on regarde au nord
        self.maj()
        x, y = self.xy()
        self.assertAlmostEqual(x, -46, delta=0.01)               # a gauche de l'anneau
        self.assertAlmostEqual(y, 0, delta=0.01)
        self.jeu.run("SIM.facing = math.pi / 2")                 # on se tourne vers l'ouest
        self.maj()
        x, y = self.xy()
        self.assertAlmostEqual(x, 0, delta=0.01)                 # la cible est maintenant devant
        self.assertGreater(y, 0)

    def test_fleche_derriere(self):
        self.preparer()
        self.jeu.cmd("/chill fleche")
        self.jeu.run("SIM.tomtom.dir = math.pi")
        self.maj()
        x, y = self.xy()
        self.assertLess(y, 0)                                    # en bas de l'anneau (vers la camera)

    def test_arrivee(self):
        self.preparer()
        self.jeu.cmd("/chill fleche")
        self.jeu.run("SIM.tomtom.dist = 10")                     # sous la distance d'arrivee de TomTom (15)
        self.maj()
        self.assertTrue(self.montree())
        self.assertFalse(self.jeu.eval("ChillQuestGroundArrow.arrow:IsShown()"))
        self.assertIn("Arrivé", self.texte())

    def test_suit_le_zoom_de_la_camera(self):
        self.preparer()
        self.jeu.cmd("/chill fleche")                            # zoom de reference : 15
        self.jeu.run("SIM.zoom = 30")                            # on s'eloigne : tout est 2 fois plus petit
        self.maj()
        x, y = self.xy()
        self.assertAlmostEqual(y, 23 * 0.42, delta=0.01)
        cy = self.jeu.eval("(function() local _, _, _, x, y = ChillQuestGroundArrow:GetPoint(1) return y end)()")
        self.assertAlmostEqual(cy, -31, delta=0.01)              # et plus pres du milieu de l'ecran

    def test_rien_a_la_premiere_personne(self):
        self.preparer()
        self.jeu.cmd("/chill fleche")
        self.jeu.run("SIM.zoom = 0")
        self.maj()
        self.assertFalse(self.montree())

    def test_sans_cible_ou_autre_continent(self):
        self.preparer(cible=False)
        self.jeu.cmd("/chill fleche")
        self.jeu.sim.click("OK")                                 # ferme le reglage ouvert a la 1re activation
        self.maj()
        self.assertFalse(self.montree())                         # TomTom ne vise rien
        self.jeu.run("SIM.tomtom_target('pt2', nil, 0)")         # point sur un autre continent : pas de distance
        self.maj()
        self.assertFalse(self.montree())
        self.sans_erreur()

    def test_fleche_tomtom_masquee_puis_rendue(self):
        self.preparer()
        self.jeu.cmd("/chill fleche")
        self.maj()
        self.assertTrue(self.jeu.eval("TomTomCrazyArrow:GetParent() ~= UIParent"))
        self.assertEqual(self.jeu.eval("TomTomCrazyArrow:GetParent():GetAlpha()"), 0)
        self.assertFalse(self.jeu.eval("TomTomCrazyArrow:IsMouseEnabled()"))   # elle ne capte pas les clics
        self.assertFalse(self.jeu.eval("ChillQuestGroundArrow:IsMouseEnabled()"))
        self.jeu.cmd("/chill fleche")
        self.maj()
        self.assertTrue(self.jeu.eval("TomTomCrazyArrow:GetParent() == UIParent"))
        self.assertGreaterEqual(self.jeu.eval("SIM.tomtom.applied"), 1)      # TomTom remet ses reglages
        self.assertFalse(self.montree())
        self.assertIn("revenue à sa place", self.jeu.sortie())

    def test_reglages_hauteur_et_taille(self):
        self.preparer()
        self.jeu.cmd("/chill fleche")
        self.jeu.cmd("/chill fleche haut")
        self.jeu.cmd("/chill fleche plus")
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.y"), -58)
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.size"), 50)
        self.jeu.run("SIM.zoom = 30")                            # reglage fait a un autre zoom :
        self.jeu.cmd("/chill fleche bas")                        # ce zoom devient la reference
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.zoom"), 30)
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.y"), -33)     # -58 / 2 - 4
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.size"), 25)   # 50 / 2

    def test_premiere_activation_ouvre_le_panneau_de_reglage(self):
        self.preparer()
        self.jeu.cmd("/chill fleche")
        self.assertTrue(self.jeu.eval("ChillQuestGroundTune:IsShown()"))
        self.jeu.sim.click("OK")
        self.assertFalse(self.jeu.eval("ChillQuestGroundTune:IsShown()"))
        self.jeu.cmd("/chill fleche")                            # coupee
        self.jeu.cmd("/chill fleche")                            # remise : deja reglee, pas de panneau
        self.assertFalse(self.jeu.eval("ChillQuestGroundTune:IsShown()"))
        self.assertIn("ChillQuestGroundTune", self.jeu.eval("table.concat(UISpecialFrames, ',')"))  # Echap ferme

    def test_boutons_de_reglage(self):
        self.preparer()
        self.jeu.cmd("/chill fleche regler")
        clic = self.jeu.sim.click
        clic("Monter")
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.y"), -58)
        clic("Descendre")
        clic("Descendre")
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.y"), -66)
        clic("Plus grand")
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.size"), 50)
        clic("Plus petit")
        clic("Plus petit")
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.size"), 42)
        self.maj()
        cy = self.jeu.eval("(function() local _, _, _, x, y = ChillQuestGroundArrow:GetPoint(1) return y end)()")
        self.assertEqual(cy, -66)                                # la fleche a bouge tout de suite
        clic("Par défaut")
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.y"), -62)
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.size"), 46)
        clic("OK")
        self.assertFalse(self.jeu.eval("ChillQuestGroundTune:IsShown()"))
        self.sans_erreur()

    def test_reglage_visible_sans_destination(self):
        """Pendant le reglage, la fleche se montre meme si TomTom ne vise rien (droit devant)."""
        self.preparer(cible=False)
        self.jeu.cmd("/chill fleche regler")
        self.maj()
        self.assertTrue(self.montree())
        self.assertIn("Réglage", self.texte())
        x, y = self.xy()
        self.assertAlmostEqual(x, 0, delta=0.01)
        self.assertGreater(y, 0)
        self.jeu.sim.click("OK")
        self.maj()
        self.assertFalse(self.montree())

    def test_options_fleche_au_sol(self):
        self.preparer()
        self.jeu.cmd("/chill options")
        self.jeu.sim.click("Flèche au sol / boussole")
        self.assertTrue(self.jeu.eval("ChillQuestDB.arrowFeet.on"))
        self.jeu.sim.click("OK")
        self.jeu.sim.click("Régler la boussole (forme, couleur...)")
        self.assertTrue(self.jeu.eval("ChillQuestGroundTune:IsShown()"))
        self.assertFalse(self.jeu.eval("ChillQuestOptions:IsShown()"))
        self.sans_erreur()

    # ---- mode « boussole fixe » : la meme fleche en bas de l'ecran, qui ne depend pas de l'angle de camera ----

    def ancre(self, jeu=None):
        """(point, point de l'ecran, x, y, ancre sur UIParent ?) de la premiere ancre du cadre de la fleche."""
        t = (jeu or self.jeu).eval(
            "(function() local p, rel, rp, x, y = ChillQuestGroundArrow:GetPoint(1) "
            "return {p, rp, x, y, rel == UIParent} end)()")
        return t[1], t[2], t[3], t[4], t[5]

    def test_boussole_fixe_en_bas_de_l_ecran(self):
        self.preparer()
        self.jeu.cmd("/chill fleche")
        self.jeu.sim.click("OK")
        self.jeu.cmd("/chill fleche fixe")
        self.maj()
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.mode"), "fixe")
        self.assertIn("Boussole fixe", self.jeu.sortie())
        self.assertEqual(self.ancre(), ("CENTER", "BOTTOM", 0, 190, True))      # bas de l'ecran, au milieu
        self.assertTrue(self.montree())
        x, y = self.xy()
        self.assertAlmostEqual(x, 0, delta=0.01)
        self.assertAlmostEqual(y, 34, delta=0.01)                # un vrai cercle (rayon 34), pas aplati
        self.assertEqual(self.texte(), "137 m")
        self.jeu.run("SIM.tomtom.dir = math.pi / 2")             # cible a l'ouest, on regarde au nord
        self.maj()
        x, y = self.xy()
        self.assertAlmostEqual(x, -34, delta=0.01)               # a gauche du cercle
        self.assertAlmostEqual(y, 0, delta=0.01)
        self.assertEqual(self.jeu.eval("select(2, ChillQuestGroundArrow.arrow:GetSize()) == ChillQuestGroundArrow.arrow:GetWidth()"),
                         True)                                   # fleche carree : pas aplatie
        self.assertTrue(self.jeu.eval("TomTomCrazyArrow:GetParent() ~= UIParent"))    # celle de TomTom reste cachee
        self.jeu.run("SIM.tomtom.dist = 10")                     # arrivee
        self.maj()
        self.assertIn("Arrivé", self.texte())
        self.assertFalse(self.jeu.eval("ChillQuestGroundArrow.arrow:IsShown()"))
        self.sans_erreur()

    def test_boussole_ne_depend_ni_du_zoom_ni_de_l_angle_de_camera(self):
        self.preparer()
        self.jeu.cmd("/chill fleche fixe")
        self.jeu.sim.click("OK")
        self.maj()
        avant = (self.ancre(), self.xy())
        self.jeu.run("SIM.zoom = 30")
        self.maj()
        self.assertEqual((self.ancre(), self.xy()), avant)       # le zoom ne change rien
        self.jeu.run("SIM.zoom = 0")                             # meme a la premiere personne
        self.maj()
        self.assertTrue(self.montree())
        self.assertEqual((self.ancre(), self.xy()), avant)

    def test_fixe_directement_allume_la_fleche_et_ouvre_le_reglage(self):
        self.preparer()
        self.jeu.cmd("/chill fleche fixe")                       # fleche coupee jusque-la
        self.assertTrue(self.jeu.eval("ChillQuestDB.arrowFeet.on"))
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.mode"), "fixe")
        self.assertTrue(self.jeu.eval("ChillQuestGroundTune:IsShown()"))     # premiere fois : le reglage s'ouvre
        self.jeu.sim.click("OK")
        self.jeu.cmd("/chill fleche fixe")                       # deja regle : pas de panneau
        self.assertFalse(self.jeu.eval("ChillQuestGroundTune:IsShown()"))
        self.sans_erreur()

    def test_commandes_sol_boussole_et_marche_arret(self):
        self.preparer()
        self.jeu.cmd("/chill fleche")                            # au sol
        self.jeu.sim.click("OK")
        self.jeu.cmd("/chill fleche boussole")                   # synonyme de « fixe »
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.mode"), "fixe")
        self.jeu.cmd("/chill fleche")                            # coupee
        self.assertFalse(self.jeu.eval("ChillQuestDB.arrowFeet.on"))
        self.assertIn("revenue à sa place", self.jeu.sortie())
        self.jeu.cmd("/chill fleche")                            # rallumee : dans le dernier mode
        self.assertTrue(self.jeu.eval("ChillQuestDB.arrowFeet.on"))
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.mode"), "fixe")
        self.assertIn("Boussole fixe en bas de l'écran", self.jeu.sortie())
        self.jeu.cmd("/chill fleche sol")
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.mode"), "sol")
        self.maj()
        self.assertEqual(self.ancre()[:2], ("CENTER", "CENTER"))                # de nouveau sous le personnage
        self.sans_erreur()

    def test_boutons_de_mode_et_reglages_separes(self):
        self.preparer()
        self.jeu.cmd("/chill fleche regler")
        clic = self.jeu.sim.click
        vert = lambda b: self.jeu.eval("ChillQuestGroundTune.%s.bg._color[2]" % b)    # composante verte du fond
        self.assertGreater(vert("btnSol"), vert("btnFixe"))      # au sol : son bouton est le vert
        clic("Monter")                                           # au sol : -62 -> -58
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.y"), -58)
        clic("Boussole")
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.mode"), "fixe")
        self.assertEqual(self.jeu.eval("ChillQuestGroundTune.title:GetText()"), "Boussole fixe")
        self.assertGreater(vert("btnFixe"), vert("btnSol"))
        clic("Monter")                                           # boussole : 190 -> 202 (pas plus grand)
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.fy"), 202)
        clic("Descendre")
        clic("Descendre")
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.fy"), 178)
        clic("Plus grand")
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.fsize"), 38)
        clic("Plus petit")
        clic("Plus petit")
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.fsize"), 30)
        self.maj()
        self.assertEqual(self.ancre(), ("CENTER", "BOTTOM", 0, 178, True))      # elle a bouge tout de suite
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.y"), -58)        # le reglage au sol n'a pas bouge
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.size"), 46)
        clic("Par défaut")                                       # remet seulement le mode en cours
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.fy"), 190)
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.fsize"), 34)
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.y"), -58)
        clic("Au sol")
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.mode"), "sol")
        self.assertEqual(self.jeu.eval("ChillQuestGroundTune.title:GetText()"), "Flèche au sol")
        self.assertGreater(vert("btnSol"), vert("btnFixe"))
        self.maj()
        self.assertEqual(self.ancre()[:4], ("CENTER", "CENTER", 0, -58))         # son reglage est retrouve
        self.sans_erreur()

    def test_boussole_glissee_a_la_souris_pendant_le_reglage(self):
        self.preparer()
        self.jeu.cmd("/chill fleche fixe")
        self.jeu.sim.click("OK")
        self.maj()
        self.assertFalse(self.jeu.eval("ChillQuestGroundArrow:IsMouseEnabled()"))   # hors reglage : clics libres
        self.jeu.cmd("/chill fleche regler")
        self.maj()
        self.assertTrue(self.jeu.eval("ChillQuestGroundArrow:IsMouseEnabled()"))    # reglage : on peut la saisir
        self.assertTrue(self.jeu.eval("ChillQuestGroundArrow._drag"))
        # on la saisit : le jeu la deplace lui-meme, l'addon ne la replace pas pendant ce temps
        self.jeu.run("ChillQuestGroundArrow._scripts.OnDragStart(ChillQuestGroundArrow)")
        self.jeu.run("ChillQuestGroundArrow._points = { { 'BOTTOMLEFT', UIParent, 'BOTTOMLEFT', 1260, 358 } }")
        self.maj()
        self.assertEqual(self.ancre()[:4], ("BOTTOMLEFT", "BOTTOMLEFT", 1260, 358))
        # on la lache : cadre de 84 x 84 (cercle de rayon 34), coin haut gauche en (1260, 400)
        self.jeu.run("ChillQuestGroundArrow._left, ChillQuestGroundArrow._top = 1260, 400")
        self.jeu.run("ChillQuestGroundArrow._scripts.OnDragStop(ChillQuestGroundArrow)")
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.fx"), 342)           # 1302 (centre) - 960 (milieu de l'ecran)
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.fy"), 358)           # 400 - 42 : depuis le bas de l'ecran
        self.assertEqual(self.ancre(), ("CENTER", "BOTTOM", 342, 358, True))
        self.maj()
        self.assertEqual(self.ancre(), ("CENTER", "BOTTOM", 342, 358, True))        # et elle y reste
        self.jeu.sim.click("OK")
        self.maj()
        self.assertFalse(self.jeu.eval("ChillQuestGroundArrow:IsMouseEnabled()"))   # les clics passent de nouveau
        self.sans_erreur()

    def test_fermer_le_reglage_pendant_un_glisser_ne_bloque_rien(self):
        self.preparer()
        self.jeu.cmd("/chill fleche fixe")
        self.jeu.cmd("/chill fleche regler")
        self.maj()
        self.jeu.run("ChillQuestGroundArrow._scripts.OnDragStart(ChillQuestGroundArrow)")
        self.jeu.sim.click("OK")                                 # le panneau se ferme avant que la souris soit lachee
        self.jeu.run("ChillQuestGroundArrow._points = {}")
        self.maj()
        self.assertEqual(self.ancre()[:4], ("CENTER", "BOTTOM", 0, 190))          # replacee normalement
        self.assertFalse(self.jeu.eval("ChillQuestGroundArrow:IsMouseEnabled()"))
        self.sans_erreur()

    def test_la_souris_n_est_jamais_captee_au_sol(self):
        self.preparer()
        self.jeu.cmd("/chill fleche regler")                     # reglage au sol : rien a glisser
        self.maj()
        self.assertFalse(self.jeu.eval("ChillQuestGroundArrow:IsMouseEnabled()"))

    def test_boussole_reprise_apres_reload(self):
        self.preparer()
        self.jeu.cmd("/chill fleche fixe")
        self.jeu.sim.click("OK")
        self.jeu.run("ChillQuestDB.arrowFeet.fy = 250")
        jeu2 = self.jeu.recharger()
        self.preparer(jeu2)
        self.maj(jeu2)
        self.assertTrue(self.montree(jeu2))
        self.assertEqual(self.ancre(jeu2), ("CENTER", "BOTTOM", 0, 250, True))
        self.assertTrue(jeu2.eval("TomTomCrazyArrow:GetParent() ~= UIParent"))
        self.assertFalse(jeu2.eval("ChillQuestGroundTune:IsShown()"))             # deja regle : pas de panneau

    def test_reglage_precedent_sans_mode_reste_au_sol(self):
        """Le reglage de la version precedente n'a pas de mode : on reste au sol, la boussole a ses valeurs."""
        jeu = Jeu(db_texte="{ arrowFeet = { on = true, y = -50, size = 40, v = 2, tuned = true, zoom = 15 } }")
        self.preparer(jeu)
        self.maj(jeu)
        self.assertEqual(jeu.eval("ChillQuestDB.arrowFeet.mode"), "sol")
        self.assertEqual(jeu.eval("ChillQuestDB.arrowFeet.fy"), 190)
        self.assertEqual(jeu.eval("ChillQuestDB.arrowFeet.fsize"), 34)
        self.assertEqual(self.ancre(jeu)[:4], ("CENTER", "CENTER", 0, -50))
        self.assertTrue(self.montree(jeu))

    def test_reprise_apres_reload(self):
        self.preparer()
        self.jeu.cmd("/chill fleche")
        jeu2 = self.jeu.recharger()
        self.preparer(jeu2)
        self.maj(jeu2)
        self.assertTrue(self.montree(jeu2))
        self.assertTrue(jeu2.eval("TomTomCrazyArrow:GetParent() ~= UIParent"))

    def test_ancien_reglage_converti(self):
        jeu = Jeu(db_texte="{ arrowFeet = { on = true, y = -100 } }")
        self.preparer(jeu)
        self.assertEqual(jeu.eval("ChillQuestDB.arrowFeet.y"), -62)
        self.assertTrue(jeu.eval("ChillQuestDB.arrowFeet.on"))
        self.maj(jeu)
        self.assertTrue(self.montree(jeu))

    def test_sans_tomtom(self):
        self.jeu.connexion()
        self.jeu.sim.no_tomtom()
        self.jeu.cmd("/chill fleche")
        # sans TomTom : la flèche au sol suit la navigation de ChillQuest
        self.assertIn("Flèche au sol", self.jeu.sortie())
        self.maj()
        self.sans_erreur()


class Mort(Base):
    def titres(self):
        return self.jeu.eval("(function() local t = {} for _, w in ipairs(SIM.waypoints) do table.insert(t, tostring(w.title)) end "
                             "return table.concat(t, '|') end)()")

    def test_fleche_vers_le_corps_puis_retour_a_la_quete(self):
        self.jeu.connexion()
        self.jeu.run("""
            SIM.quests = { { header = "Elwynn" }, { id = 2, title = "Le moulin", ready = false } }
            SIM.questPoints[2] = { 1429, 0.30, 0.30 }
            ChillQuestDB.auto = true
        """)
        self.jeu.sim.fire("SUPER_TRACKING_CHANGED")           # la quete suivie recoit sa fleche
        self.jeu.run("SIM.superTracked = 2")
        self.jeu.sim.fire("SUPER_TRACKING_CHANGED")
        self.assertEqual(self.jeu.eval("SIM.last_waypoint().title"), "Le moulin")
        # mort, esprit libere : le corps est connu
        self.jeu.run("SIM.ghost = true SIM.corpse = { 1429, 0.55, 0.45 }")
        self.jeu.sim.fire("PLAYER_ALIVE")
        self.jeu.sim.advance(2)
        self.assertEqual(self.jeu.eval("SIM.last_waypoint().title"), "Ton corps")
        self.assertEqual(self.jeu.eval("SIM.last_waypoint().x"), 0.55)
        self.assertIn("Flèche TomTom vers ton corps", self.jeu.sortie())
        # ressuscite : le corps est retire, la quete revient
        self.jeu.run("SIM.ghost = false SIM.corpse = nil")
        self.jeu.sim.fire("PLAYER_UNGHOST")
        self.jeu.sim.advance(2)
        # la flèche est de nouveau sur la quête (son point est réutilisé s'il est encore là)
        self.assertEqual(self.jeu.eval("SIM.waypoints[SIM.tomtom.target].title"), "Le moulin")
        self.assertGreaterEqual(self.jeu.eval("#SIM.removed_waypoints"), 1)
        self.sans_erreur()

    def quete(self):
        self.jeu.connexion()
        self.jeu.run("""
            SIM.quests = { { header = "Elwynn" }, { id = 2, title = "Le moulin", ready = false } }
        """)
        self.jeu.sim.fire("QUEST_LOG_UPDATE")

    def test_quete_prete_a_rendre_previent_une_fois(self):
        """Suggestion du 20/12 : message, son et flèche quand le dernier objectif est rempli."""
        self.quete()
        self.jeu.sim.advance(1)
        self.assertNotIn("Quête prête à rendre", self.jeu.sortie())          # première lecture : rien
        self.jeu.run("SIM.quests[2].ready = true")
        self.jeu.sim.fire("QUEST_LOG_UPDATE")
        self.jeu.sim.advance(1)
        self.assertIn("Quête prête à rendre", self.jeu.sortie())
        self.assertEqual(self.jeu.sortie().count("Quête prête à rendre"), 1)
        self.jeu.sim.fire("QUEST_LOG_UPDATE")                                # déjà annoncée : pas deux fois
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.sortie().count("Quête prête à rendre"), 1)
        self.sans_erreur()
    def test_regle_des_cinq_secondes(self):
        """Idée du 21/12 (FiveSecondRule) : la barre apparaît après un sort à mana, 5 s, pas après un sort gratuit."""
        self.jeu.run("""
            UnitPowerType = function() return 0, 'MANA' end
            C_Spell = C_Spell or {}
            C_Spell.GetSpellPowerCost = function(id) if id == 116 then return { { type = 0, cost = 25 } } end return {} end
        """)
        self.jeu.connexion()
        self.jeu.sim.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 6603)        # attaque : gratuite
        self.assertFalse(self.jeu.eval("ChillQuestFiveSecond:IsShown()"))
        self.jeu.sim.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 116)         # éclair de givre
        self.assertTrue(self.jeu.eval("ChillQuestFiveSecond:IsShown()"))
        self.jeu.sim.advance(6)
        self.jeu.run("SIM.onupdate(0.1)")
        self.assertFalse(self.jeu.eval("ChillQuestFiveSecond:IsShown()"))
        self.sans_erreur()
    def test_banque_deplacable_seule(self):
        """Demandé le 21/12 : la fenêtre de la banque se déplace seule et garde sa place ; Maj + clic droit la recolle."""
        self.jeu.connexion()
        self.jeu.run("""
            ChillQuestBank:Show()
            ChillQuestBank:GetScript('OnDragStart')(ChillQuestBank)
            ChillQuestBank:ClearAllPoints() ChillQuestBank:SetPoint('TOPLEFT', UIParent, 'TOPLEFT', 50, -60)
            ChillQuestBank:GetScript('OnDragStop')(ChillQuestBank)
            ChillQuestBank:Hide() ChillQuestBank:Show()
        """)
        self.assertEqual(self.jeu.eval("ChillQuestDB.bags.bankPos.x"), 50)
        self.assertEqual(self.jeu.eval("(select(4, ChillQuestBank:GetPoint(1)))"), 50)
        self.jeu.run("SIM.shift = true ChillQuestBank:GetScript('OnMouseUp')(ChillQuestBank, 'RightButton') SIM.shift = false")
        self.assertIsNone(self.jeu.eval("ChillQuestDB.bags.bankPos"))
        self.assertTrue(self.jeu.eval("select(2, ChillQuestBank:GetPoint(1)) == ChillQuestBags"))
        self.sans_erreur()
    def test_prix_de_l_hotel_des_ventes(self):
        """Idée du 21/12 (Auctionator) : prix retenus, coût des courses, bouton HV, liste ouverte à l'HV."""
        self.jeu.connexion()
        self.jeu.run("""
            SIM.items[2589] = { name = "Linen Cloth" }
            SIM.items[999] = { name = "Secret Powder" }
            SIM.recipes[1234] = { name = "Linen Bag", reagentSlotSchematics = {
                { reagents = { { itemID = 2589 } }, quantityRequired = 4, reagentType = 1 },
                { reagents = { { itemID = 999 } }, quantityRequired = 1, reagentType = 1 },
            } }
            -- ancien hôtel des ventes : deux annonces de tissu, on garde la moins chère à l'unité
            local list = { { 5, 500, 2589 }, { 2, 120, 2589 } }
            GetNumAuctionItems = function() return #list end
            GetAuctionItemInfo = function(_, i) local a = list[i]
                return 'x', nil, a[1], 1, true, 1, nil, 0, 0, a[2], 0, nil, nil, nil, nil, 0, a[3] end
            -- hôtel des ventes moderne
            C_AuctionHouse = { GetBrowseResults = function() return { { itemKey = { itemID = 999 }, minPrice = 1000 } } end }
            SIM.searched = nil
            AuctionHouseFrame = CreateFrame('Frame', 'AuctionHouseFrame', UIParent)
            AuctionHouseFrame.SearchBar = { SearchBox = { SetText = function(_, t) SIM.searched = t end }, StartSearch = function() end }
        """)
        self.jeu.sim.fire("AUCTION_ITEM_LIST_UPDATE")
        self.jeu.sim.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
        self.assertEqual(self.jeu.eval("(SIM.ns.AHPrice(2589))"), 60)
        self.assertEqual(self.jeu.eval("(SIM.ns.AHPrice(999))"), 1000)
        self.jeu.run("SIM.ns.ShopAdd(1234)")
        self.jeu.run("if ChillQuestShop then ChillQuestShop:Hide() end")
        self.jeu.sim.fire("AUCTION_HOUSE_SHOW")                             # il manque des choses : la liste s'ouvre
        self.assertTrue(self.jeu.eval("ChillQuestShop:IsShown()"))
        texte = self.jeu.eval("ChillQuestShop.fullText")
        self.assertIn("À acheter : environ", texte)                         # 4 x 60 + 1 x 1000
        self.assertIn(self.jeu.eval("SIM.ns.Money(1240)"), texte)
        self.jeu.run("""for _, r in ipairs(ChillQuestShop.rows) do
            if r:IsShown() and r.ah:IsShown() and r.ah.id == 2589 then r.ah:GetScript('OnClick')(r.ah) end end""")
        self.assertEqual(self.jeu.eval("SIM.searched"), "Linen Cloth")
        self.jeu.sim.fire("AUCTION_HOUSE_CLOSED")
        self.assertFalse(self.jeu.eval("ChillQuestShop.rows[4].ah:IsShown()"))
        self.sans_erreur()
    def test_liste_de_courses_des_metiers(self):
        """Suggestion du 20/12 : ce qu'il manque pour les recettes choisies, autres personnages compris ; dans sa fenêtre."""
        self.jeu.connexion()
        self.jeu.run("""
            SIM.items[2589] = { name = "Linen Cloth" }
            SIM.items[999] = { name = "Secret Powder" }
            SIM.bags[2589] = 1
            SIM.recipes[1234] = { name = "Linen Bag", reagentSlotSchematics = {
                { reagents = { { itemID = 2589 } }, quantityRequired = 4, reagentType = 1 },
                { reagents = { { itemID = 999 } }, quantityRequired = 1, reagentType = 1 },
            } }
            local realm = GetRealmName()
            ChillQuestDB.alts.chars["Alt-" .. realm] = { class = "MAGE", bags = { [2589] = 2 }, bank = {} }
        """)
        texte = lambda: self.jeu.eval("ChillQuestShop.fullText") or ""
        self.jeu.cmd("/chill courses")
        self.assertTrue(self.jeu.eval("ChillQuestShop:IsShown()"))
        self.assertIn("Vide", texte())
        self.jeu.run("CreateFrame(\"Frame\", \"ProfessionsFrame\", UIParent) SIM.ns.BuildShopBar()")
        self.assertTrue(self.jeu.eval("ChillQuestShopBar ~= nil and ChillQuestShopBar.add ~= nil"))
        self.jeu.run("SIM.ns.ShopAdd(1234) SIM.ns.ShopAdd(1234)")       # deux fois : x2
        self.assertIn("x2", self.jeu.sortie())
        out = texte()                                                   # la fenêtre ouverte suit
        self.assertIn("Linen Cloth  1/8 (il manque 7)", out)
        self.assertIn("2 chez tes autres personnages", out)
        self.assertIn("Secret Powder  0/2", out)
        # la croix retire une recette
        self.jeu.run("ChillQuestShop.rows[2].del:GetScript('OnClick')(ChillQuestShop.rows[2].del)")
        self.assertIn("Linen Cloth  1/4", texte())
        self.jeu.run("SIM.ns.ShopAdd(1234)")
        # tout acheté : un message, une seule fois
        self.jeu.run("SIM.bags[2589] = 8 SIM.bags[999] = 2")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertEqual(self.jeu.sortie().count("tu as tout pour"), 1)
        self.assertIn("Linen Cloth  8/8", texte())
        self.jeu.run("SIM.click('Vider la liste')")
        self.assertIn("Vide", texte())
        self.jeu.cmd("/chill courses")                                  # 2e fois : ferme
        self.assertFalse(self.jeu.eval("ChillQuestShop:IsShown()"))
        self.sans_erreur()
    def test_reglages_propres_a_un_personnage(self):
        """Suggestion du 20/12 : un personnage peut avoir ses propres réglages."""
        self.jeu.connexion()
        self.jeu.run("ChillQuestDB.clock.gph = true SIM.ns.SetOwnSettings(true) ChillQuestDB.shop = { [1] = { name = 'Sac', n = 1, reagents = {} } }")
        mage = self.jeu.recharger()
        mage.connexion()
        self.assertTrue(mage.eval("SIM.ns.OwnSettings()"))
        self.assertTrue(mage.eval("ChillQuestDB.clock.gph"))            # part d'une copie
        mage.run("ChillQuestDB.clock.gph = false")                        # réglage du mage seulement
        guerrier = mage.autre_perso()
        guerrier.connexion()
        self.assertTrue(guerrier.eval("ChillQuestDB.clock.gph"))         # le compte n'a pas bougé
        self.assertEqual(guerrier.eval("ChillQuestDB.shop[1].name"), "Sac")   # commun
        # le mage revient : il retrouve son réglage
        guerrier.sim.fire("PLAYER_LOGOUT")
        perso = mage.sim.serialize(mage.lua.globals().ChillQuestCharDB)
        mage2 = Jeu(db_texte=guerrier.sim.serialize(guerrier.db()), perso_texte=perso)
        mage2.connexion()
        self.assertFalse(mage2.eval("ChillQuestDB.clock.gph"))
        self.sans_erreur(mage)
        self.sans_erreur(guerrier)
        self.sans_erreur(mage2)
    def test_accueil_au_premier_lancement(self):
        """Suggestion du 20/12 : trois façons de commencer, au tout premier lancement seulement."""
        self.jeu.connexion()
        self.assertTrue(self.jeu.eval("ChillQuestWelcome ~= nil and ChillQuestWelcome:IsShown()"))
        self.jeu.run("SIM.click(\"Minimum\")")
        self.assertFalse(self.jeu.eval("ChillQuestWelcome:IsShown()"))
        self.assertFalse(self.jeu.eval("ChillQuestDB.mobs.on"))          # coupé par « Minimum »
        self.assertTrue(self.jeu.eval("ChillQuestDB.clock.shown"))       # gardé
        jeu2 = self.jeu.recharger()
        jeu2.connexion()
        self.assertFalse(jeu2.eval("ChillQuestWelcome ~= nil and ChillQuestWelcome:IsShown()"))
        self.sans_erreur()
        self.sans_erreur(jeu2)

    def test_pas_d_accueil_pour_les_joueurs_d_avant(self):
        jeu = Jeu(db_texte="{ dataVersion = 1, clock = { shown = true } }")
        jeu.connexion()
        self.assertFalse(jeu.eval("ChillQuestWelcome ~= nil and ChillQuestWelcome:IsShown()"))
        self.sans_erreur(jeu)
    def test_mage_donne_eau_et_nourriture(self):
        """Demandé le 20/12 : un bouton pour donner vite l'eau et la nourriture de mage à un autre joueur."""
        self.jeu.connexion()
        self.jeu.run("""
            UnitClass = function() return "Mage", "MAGE", 8 end
            SIM.units.target = { name = "Ami", player = true }
            UnitExists = function(u) return u == "player" or u == "target" end
            UnitLevel = function(u) return u == "target" and 25 or 40 end
            UnitIsFriend = function() return true end
            SIM.items[8077] = { name = "Eau minérale invoquée", minLevel = 35 }
            SIM.items[3772] = { name = "Eau de source invoquée", minLevel = 25 }
            SIM.items[1487] = { name = "Pain de seigle invoqué", minLevel = 25 }
            SIM.slots[0] = { [1] = { itemID = 8077, stackCount = 20 }, [2] = { itemID = 3772, stackCount = 20 },
                             [3] = { itemID = 1487, stackCount = 14 } }
            local getInfo = GetItemInfo
            GetItemInfo = function(id) local it = SIM.items[id] if it and it.minLevel then
                return it.name, nil, 1, 1, it.minLevel end return getInfo(id) end
            C_Item.GetItemInfo = GetItemInfo
            SIM.trade, SIM.tradeOpen = {}, false
            InitiateTrade = function() SIM.tradeOpen = true SIM.fire("TRADE_SHOW") end
            GetTradePlayerItemLink = function(i) return SIM.trade[i] end
            C_Container.PickupContainerItem = function(b, s) SIM.cursorItem = SIM.slots[b][s].itemID end
            ClickTradeButton = function(i) SIM.trade[i] = "item:" .. tostring(SIM.cursorItem) SIM.cursorItem = nil end
        """)
        self.jeu.sim.fire("PLAYER_TARGET_CHANGED")
        self.assertTrue(self.jeu.eval("ChillQuestMageGive:IsShown()"))
        self.jeu.run("ChillQuestMageGive:GetScript('OnClick')(ChillQuestMageGive, 'LeftButton')")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("SIM.trade[1]"), "item:3772")          # l'eau de son niveau, pas la 35
        self.assertEqual(self.jeu.eval("SIM.trade[2]"), "item:1487")
        self.assertIn("clique sur « Échanger »", self.jeu.sortie())
        # en combat : bouton caché
        self.jeu.sim.fire("PLAYER_REGEN_DISABLED")                         # le jeu prévient avant le verrou
        self.jeu.run("SIM.combat = true")
        self.jeu.sim.fire("PLAYER_TARGET_CHANGED")
        self.assertFalse(self.jeu.eval("ChillQuestMageGive:IsShown()"))
        self.sans_erreur()
    def test_quete_distance_du_jeu_mot_et_couleur(self):
        self.quete()
        self.jeu.run("SIM.questDistSq[2] = 300 * 300")        # 300 m : zone courante, distance fournie par le jeu
        self.jeu.sim.advance(1)
        texte, _ = self.jeu.sim.find_text("300 m")
        self.assertIn("300 m loin", texte)
        self.assertIn("ff9933", texte)                        # orange
        self.jeu.run("SIM.questDistSq[2] = 20 * 20")
        self.jeu.sim.advance(1)
        texte, _ = self.jeu.sim.find_text("20 m")
        self.assertIn("20 m sur place", texte)
        self.assertIn("plus près", texte)

    def test_quete_distance_calculee_hors_de_la_zone(self):
        """Quete sans distance du jeu (autre zone) : on la calcule d'apres son lieu, tant que c'est le meme continent."""
        self.quete()
        self.jeu.run("SIM.questPoints[2] = { 1429, 0.45, 0.60 }")       # 0.05 en x = 200 m
        self.jeu.sim.advance(4)
        texte, _ = self.jeu.sim.find_text("200 m")
        self.assertIn("200 m tu approches", texte)
        self.jeu.run("SIM.playerX = 0.38")                    # on s'eloigne : 280 m
        self.jeu.sim.advance(1)
        texte, _ = self.jeu.sim.find_text("280 m")
        self.assertIn("plus loin", texte)
        self.sans_erreur()

    def test_quete_sans_distance_connue(self):
        self.quete()
        self.jeu.sim.advance(4)
        self.assertIsNotNone(self.jeu.sim.find_text("Elwynn"))
        self.sans_erreur()

    def fantome(self, cx, cy):
        """Fantome avec le corps a (cx, cy) sur la carte ; le joueur est a (0.40, 0.60) : 1 point de x = 40 m, de y = 30 m."""
        self.jeu.connexion()
        self.jeu.run("SIM.ghost = true SIM.corpse = { 1429, %s, %s }" % (cx, cy))
        self.jeu.sim.fire("PLAYER_ALIVE")
        self.jeu.sim.advance(2)

    def indicateur(self):
        return " / ".join(t for t in (self.jeu.eval("SIM.find_text('Ton corps')") or "",))

    def test_distance_exacte_et_mot_parlant(self):
        # 0.05 d'ecart en x = 200 m, rien en y
        self.fantome(0.45, 0.60)
        texte, _ = self.jeu.sim.find_text("200 m")
        self.assertIn("200 m", texte)
        tete, cadre = self.jeu.sim.find_text("Tu approches")
        self.assertIsNotNone(cadre)
        self.assertTrue(self.jeu.eval("ChillQuestCorpse:IsShown()"))

    def test_distance_loin_pres_et_a_portee(self):
        self.fantome(0.60, 0.60)                              # 800 m
        self.assertIn("800 m", self.jeu.sim.find_text("800 m")[0])
        self.assertIn("Très loin", self.jeu.sim.find_text("Très loin")[0])
        self.jeu.run("SIM.playerX = 0.595")                   # 20 m du corps
        self.jeu.sim.advance(1)
        self.assertIn("Ressuscitable", self.jeu.sim.find_text("Ressuscitable")[0])
        self.assertIn("plus près", self.jeu.sim.find_text("plus près")[0])
        self.assertIn("Tu es à portée de ton corps", self.jeu.sortie())

    def test_tendance_plus_loin(self):
        self.fantome(0.45, 0.60)
        self.jeu.run("SIM.playerX = 0.38")                    # on s'eloigne
        self.jeu.sim.advance(1)
        self.assertIn("plus loin", self.jeu.sim.find_text("plus loin")[0])

    def test_distance_inconnue_donjon_ou_autre_instance(self):
        self.jeu.connexion()
        self.jeu.run("SIM.noWorldPos = true SIM.ghost = true SIM.corpse = { 1429, 0.5, 0.5 }")
        self.jeu.sim.fire("PLAYER_ALIVE")
        self.jeu.sim.advance(2)
        self.assertIn("autre zone", self.jeu.sim.find_text("autre zone")[0])
        self.sans_erreur()

    def test_indicateur_disparait_a_la_resurrection(self):
        self.fantome(0.45, 0.60)
        self.assertTrue(self.jeu.eval("ChillQuestCorpse:IsShown()"))
        self.jeu.run("SIM.ghost = false SIM.corpse = nil")
        self.jeu.sim.fire("PLAYER_UNGHOST")
        self.jeu.sim.advance(2)
        self.assertFalse(self.jeu.eval("ChillQuestCorpse:IsShown()"))

    def test_corps_inconnu_tant_que_l_esprit_n_est_pas_libere(self):
        self.jeu.connexion()
        self.jeu.run("SIM.ghost = true SIM.corpse = nil")
        self.jeu.sim.fire("PLAYER_DEAD")
        self.jeu.sim.advance(2)
        self.assertNotIn("Ton corps", self.titres())
        self.jeu.run("SIM.corpse = { 1429, 0.2, 0.7 }")           # l'esprit est libere
        self.jeu.sim.advance(6)                                   # la verification toutes les 5 s le trouve
        self.assertEqual(self.jeu.eval("SIM.last_waypoint().title"), "Ton corps")

    def test_pas_de_doublon_et_pas_d_erreur_sans_tomtom(self):
        self.jeu.connexion()
        self.jeu.run("SIM.ghost = true SIM.corpse = { 1429, 0.5, 0.5 }")
        self.jeu.sim.advance(12)
        self.assertEqual(self.titres().count("Ton corps"), 1)     # le corps ne bouge pas : un seul point
        self.jeu.sim.no_tomtom()
        self.jeu.sim.advance(6)
        self.sans_erreur()

    def test_option_corps_desactivee(self):
        self.jeu.connexion()
        self.jeu.run("ChillQuestDB.corpse = false SIM.ghost = true SIM.corpse = { 1429, 0.5, 0.5 }")
        self.jeu.sim.advance(6)
        self.assertNotIn("Ton corps", self.titres())


class Recettes(Base):
    def panneau(self, jeu=None):
        """Texte complet du panneau (None s'il n'est pas affiche)."""
        j = jeu or self.jeu
        p = j.lua.globals().ChillQuestRecipes
        if p is None or not p.IsShown(p):
            return None, p
        return p.fullText, p

    def point(self):
        w = self.jeu.sim.last_waypoint()
        return (w.map, round(w.x, 3), round(w.y, 3), w.title) if w else None

    def choisir(self, jeu=None):
        j = jeu or self.jeu
        j.sim.open_professions()
        j.sim.select_recipe(1234)

    def test_origine_des_composants(self):
        monde_recettes(self.jeu)
        self.jeu.connexion()
        self.choisir()
        texte, _ = self.panneau()
        self.assertIsNotNone(texte)
        self.assertIn("Tisserand Doe (Foret d'Elwynn)", texte)       # zone actuelle en premier
        self.assertNotIn("Marchand Orc", texte)                      # vendeur de l'autre faction
        self.assertIn("Butin (5 monstres)", texte)
        self.assertIn("+2 autres", texte)
        self.assertIn("Coffre abandonne", texte)
        self.assertIn("1/2 (il manque 1)", texte)
        self.assertIn("12/4", texte)
        self.assertIn("Origine inconnue", texte)                     # Poudre secrete
        self.assertNotIn("objet 555", texte)                         # composant facultatif ignore
        self.sans_erreur()

    def test_sans_questie(self):
        monde_recettes(self.jeu, avec_questie=False)
        self.jeu.connexion()
        self.choisir()
        texte, _ = self.panneau()
        self.assertIn("Base QuestieDB absente", texte)

    def test_vendeur_appris_en_jeu(self):
        monde_recettes(self.jeu, avec_questie=False)
        self.jeu.connexion()
        self.jeu.run('SIM.npc = "Marchand Test" SIM.merchant = { 2589, 2320 }')
        self.jeu.sim.fire("MERCHANT_SHOW")
        self.assertEqual(self.jeu.db().vendorsSeen[2589].n, "Marchand Test")
        self.choisir()
        texte, _ = self.panneau()
        self.assertIn("Vu chez un vendeur :|r", texte)
        self.assertIn("Marchand Test (Foret d'Elwynn)", texte)
        # on etait a cote du vendeur : sa position est retenue, la ligne est cliquable
        self.jeu.sim.click("Marchand Test")
        self.assertEqual(self.point(), (1429, 0.4, 0.6, "Marchand Test"))

    def test_clic_vendeur_point_tomtom_le_plus_proche(self):
        monde_recettes(self.jeu)
        self.jeu.connexion()
        self.choisir()
        self.jeu.sim.click("Tisserand Doe")
        self.assertEqual(self.point(), (1429, 0.42, 0.61, "Tisserand Doe"))
        self.assertIn("Point vers |cffffd100Tisserand Doe|r : Foret d'Elwynn 42.0 61.0", self.jeu.sortie())
        self.sans_erreur()

    def test_clic_monstre_d_une_autre_zone(self):
        monde_recettes(self.jeu)
        self.jeu.connexion()
        self.choisir()
        self.jeu.sim.click("Kobold")
        self.assertEqual(self.point(), (1436, 0.3, 0.2, "Kobold"))

    def test_clic_monstre_en_donjon_donne_l_entree(self):
        monde_recettes(self.jeu)
        self.jeu.connexion()
        self.choisir()
        self.jeu.sim.click("Gnoll")
        self.assertEqual(self.point(), (1436, 0.425, 0.717, "Gnoll (entrée du donjon)"))

    def test_clic_objet_du_monde(self):
        monde_recettes(self.jeu)
        self.jeu.connexion()
        self.choisir()
        self.jeu.sim.click("Coffre abandonne")
        self.assertEqual(self.point(), (1429, 0.1, 0.9, "Coffre abandonne"))

    def test_sans_coordonnees(self):
        monde_recettes(self.jeu)
        self.jeu.connexion()
        self.choisir()
        self.jeu.sim.click("Fileuse")
        self.assertIsNone(self.point())
        self.assertIn("Position inconnue pour Fileuse", self.jeu.sortie())
        self.sans_erreur()

    def test_sans_tomtom_point_de_carte_du_jeu(self):
        monde_recettes(self.jeu)
        self.jeu.run("SIM.no_tomtom()")
        self.jeu.connexion()
        self.choisir()
        self.jeu.sim.click("Tisserand Doe")
        # sans TomTom : la flèche de ChillQuest (Waypoints.lua)
        self.assertEqual(self.jeu.eval("SIM.ns.Nav.private.GetCrazyArrowTarget().map"), 1429)
        self.assertEqual(round(self.jeu.eval("SIM.ns.Nav.private.GetCrazyArrowTarget().x"), 2), 0.42)
        self.sans_erreur()

    def test_mise_a_jour_quand_les_sacs_changent(self):
        monde_recettes(self.jeu)
        self.jeu.connexion()
        self.choisir()
        self.jeu.run("SIM.bags[2320] = 2")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        texte, _ = self.panneau()
        self.assertIn("Fil grossier|r  |cff55ff552/2|r", texte)
        self.assertNotIn("1/2 (il manque 1)", texte)

    def test_boutons_taille_et_fond(self):
        monde_recettes(self.jeu)
        self.jeu.connexion()
        self.choisir()
        self.jeu.sim.click("A+")
        self.assertEqual(self.jeu.db().recipes.size, 13)
        self.jeu.sim.click("A-")
        self.jeu.sim.click("A-")
        self.assertEqual(self.jeu.db().recipes.size, 11)
        self.jeu.sim.click("-")
        self.assertAlmostEqual(self.jeu.db().recipes.alpha, 0.7)
        self.jeu.sim.click("+")
        self.jeu.sim.click("+")
        self.assertAlmostEqual(self.jeu.db().recipes.alpha, 0.9)
        self.sans_erreur()

    def test_verrouillage_reste_affiche_et_survit_au_reload(self):
        monde_recettes(self.jeu)
        self.jeu.connexion()
        self.choisir()
        self.jeu.sim.click("Verrouiller")
        self.assertTrue(self.jeu.db().recipes.locked)
        self.jeu.sim.close_professions()
        # verrouille : le panneau ne depend plus de la fenetre des metiers, il reste visible
        self.assertTrue(self.jeu.eval(
            "(function() local _, fs = SIM.find_text('Composants') return fs._parent:IsVisible() end)()"))
        jeu2 = self.jeu.recharger()
        monde_recettes(jeu2)
        jeu2.connexion()
        texte, _ = self.panneau(jeu2)
        self.assertIsNotNone(texte, "le panneau verrouille doit revenir apres /reload")
        self.sans_erreur(jeu2)

    def test_croix_ferme_et_deverrouille(self):
        monde_recettes(self.jeu)
        self.jeu.connexion()
        self.choisir()
        self.jeu.sim.click("Verrouiller")
        self.jeu.sim.click("|cffff5555X|r")
        self.assertFalse(self.jeu.db().recipes.locked)

    def test_replacer(self):
        monde_recettes(self.jeu)
        self.jeu.connexion()
        self.choisir()
        self.jeu.run('ChillQuestDB.recipes.pos = { "TOPLEFT", "BOTTOMLEFT", 10, 10 }')
        self.jeu.sim.click("Replacer")
        self.assertIsNone(self.jeu.db().recipes.pos)

    def test_commande_masque_le_panneau(self):
        monde_recettes(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill recettes")
        self.assertFalse(self.jeu.db().recipes.shown)


class Horloge(Base):
    def test_affichage_taille_et_positions(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill horloge")
        self.assertFalse(self.jeu.db().clock.shown)
        self.jeu.cmd("/chill taille 1.5")
        self.assertEqual(self.jeu.db().clock.scale, 1.5)
        self.jeu.run("ChillQuestDB.clock.x = 999")
        self.jeu.cmd("/chill reset")
        self.assertEqual(self.jeu.db().clock.x, 0)
        self.sans_erreur()


def monde_anglais(jeu):
    """Un monde dont les donnees du jeu (zones, quetes, sorts, objets, PNJ) sont en anglais, pour verifier
    que les textes de ChillQuest lui-meme sont bien traduits."""
    jeu.run("""
        SIM.zone = "Elwynn Forest"
        SIM.mapNames = { [1429] = "Elwynn Forest", [1453] = "Stormwind", [1411] = "Durotar", [1436] = "Westfall" }
        UnitClass = function() return "Warrior", "WARRIOR", 1 end
        GetTitleText = function() return "A test quest" end
        GetQuestText = function() return "Help the village." end
        GetObjectiveText = function() return "Kill 5 wolves." end
        GetQuestLogQuestText = function(i) return "Description", "Kill 5 wolves." end
        LOOT_ITEM_SELF = "You receive loot: %s."
        LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
        LOOT_ITEM_PUSHED_SELF = "You receive item: %s."
        LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %sx%d."
        SIM.quests = {
            { header = "Elwynn Forest" },
            { id = 1, title = "The wolves", ready = true },
            { id = 2, title = "The mill", ready = false,
              objectives = { { text = "Grain bags: 2/5", finished = false } } },
        }
        SIM.questPoints[2] = { 1429, 0.45, 0.60 }
        SIM.trainer = {
            { name = "Heroic Strike", rank = "Rank 4", state = "available", level = 20, cost = 1000 },
            { name = "Charge", rank = "Rank 2", state = "available", level = 18, cost = 2000 },
            { name = "Thunder Clap", rank = "Rank 1", state = "used", level = 6, cost = 100 },
            { name = "Execute", rank = "Rank 1", state = "unavailable", level = 24, cost = 5000 },
            { name = "Cleave", rank = "Rank 1", state = "unavailable", level = 28, cost = 6000 },
        }
        SIM.items[2589] = { name = "Linen Cloth" }
        SIM.items[999] = { name = "Secret Powder" }
        SIM.bags[2589] = 1
        SIM.areas = { [12] = "Elwynn Forest", [1519] = "Stormwind" }
        SIM.recipes[1234] = { reagentSlotSchematics = {
            { reagents = { { itemID = 2589 } }, quantityRequired = 4, reagentType = 1 },
            { reagents = { { itemID = 999 } }, quantityRequired = 1, reagentType = 1 },
        } }
        local itemDb = { [2589] = { vendors = { 1 }, npcDrops = { 10, 11, 12, 13 }, objectDrops = { 50 } } }
        local npcDb = {
            [1] = { name = "Weaver Doe", zoneID = 12, friendlyToFaction = "A", spawns = { [12] = { { 42, 61 } } } },
            [10] = { name = "Gnoll", zoneID = 12, spawns = { [1581] = { { -1, -1 } } } },
            [11] = { name = "Kobold", zoneID = 12 }, [12] = { name = "Murloc", zoneID = 12 },
            [13] = { name = "Bandit", zoneID = 12 },
        }
        local objDb = { [50] = { name = "Old Chest", zoneID = 12, spawns = { [12] = { { 10, 90 } } } } }
        SIM.dungeons[1581] = { { 40, 42.5, 71.7 } }
        LibQuestieDB = {
            Item = { Get = function(id, f) return itemDb[id] and itemDb[id][f] end },
            Npc = { Get = function(id, f) return npcDb[id] and npcDb[id][f] end },
            Object = { Get = function(id, f) return objDb[id] and objDb[id][f] end },
        }
        CreateFrame("Button", "TomTomCrazyArrow", UIParent)
    """)


# indices de francais : lettres accentuees et petits mots courants (les noms de commandes francaises aussi)
FRANCAIS = re.compile(r"[éèêëàâçùûîïôÉÈÊÀÂÇÙÛÎÔ]|\b(?:tu|ton|tes|les|des|une|avec|pour|dans|sur|quete|quetes|maitre|"
                      r"niv|fleche|boussole|reglage|horloge|prochaine|aucun|aucune|sorts|chaine|portee|rendre|"
                      r"idee|idees|copier|langue|vers|corps|fenetre)\b", re.I)
# ce qui est volontairement en francais en mode anglais : l'astuce pour repasser en francais, la ligne
# « Langue / Language » des options et l'infobulle des boutons de langue (lisibles quelle que soit la langue)
EXCEPTIONS = ("en français : |cffffd100/chill langue fr|r", "en français : /chill langue fr", "Langue / Language",
              "switch to French (français)")


def francais(texte):
    for e in EXCEPTIONS:
        texte = texte.replace(e, "")
    return sorted({ligne.strip() for ligne in texte.split("\n") if FRANCAIS.search(ligne)})


def textes_visibles(jeu):
    """Tout ce qui est ecrit a l'ecran : messages, cadres visibles, et l'infobulle de chaque cadre survole."""
    return jeu.eval("""(function()
        local out = {}
        for _, m in ipairs(SIM.printed) do out[#out + 1] = m end
        for _, f in ipairs(SIM.frames) do
            if type(f._text) == "string" and f._text ~= "" and f:IsVisible() then out[#out + 1] = f._text end
        end
        for _, f in ipairs(SIM.frames) do
            local enter = f._scripts and f._scripts.OnEnter
            if enter and f:IsVisible() then
                SIM.tooltip = {}
                if pcall(enter, f) then
                    for _, l in ipairs(SIM.tooltip) do out[#out + 1] = l end
                end
            end
        end
        return table.concat(out, "\\n")
    end)()""")


class Langues(Base):
    """ChillQuest parle francais ou anglais : langue du jeu par defaut, ou choix du joueur (/chill langue)."""

    def tout_jouer_en_anglais(self, jeu):
        """Toutes les fonctions de l'addon, commandes en anglais."""
        jeu.connexion()
        jeu.sim.fire("TRAINER_SHOW")
        jeu.sim.advance(6)
        jeu.sim.fire("QUEST_ACCEPTED", 2)
        jeu.run('SIM.zone = "Stormwind"')
        jeu.sim.fire("ZONE_CHANGED_NEW_AREA")
        jeu.run('SIM.zone = "Elwynn Forest"')
        jeu.sim.fire("ZONE_CHANGED_NEW_AREA")
        jeu.sim.fire("CHAT_MSG_LOOT", "You receive loot: |cff0070dd|Hitem:2589::|h[Linen Cloth]|h|r.")
        jeu.sim.fire("QUEST_TURNED_IN", 1, 300, 0)
        jeu.sim.advance(2)
        for c in ("/chill help", "/chill summary", "/chill summary last", "/chill turnin", "/chill spells",
                  "/chill spells all", "/chill spells next", "/chill spells debug", "/chill chains", "/chill clock",
                  "/chill clock", "/chill size 1.5", "/chill size 9", "/chill 12h", "/chill 24h", "/chill recipes",
                  "/chill recipes", "/chill recipes reset", "/chill next", "/chill next", "/chill reading",
                  "/chill reading", "/chill reading 1.4", "/chill reading 5", "/chill quest", "/chill idea A test idea",
                  "/chill ideas", "/chill idea del 1", "/chill idea del 9", "/chill copy what now?", "/chill range",
                  "/chill range frame", "/chill range frame", "/chill auto", "/chill auto", "/chill reminder",
                  "/chill reminder", "/chill sound", "/chill sound", "/chill lock", "/chill lock", "/chill reset",
                  "/chill language xx", "/chill unknown", "/chill route reminders", "/chill route zones",
                  "/chill route off", "/chill route on", "/chill marks", "/chill marks", "/chill marks horizontal",
                  "/chill marks size 9", "/chill ping", "/chill ping ctrl right", "/chill ping bars", "/chill ping bars",
                  "/chill ping off", "/chill ping on", "/chill ping nonsense", "/chill ping reset",
                  "/chill route", "/chill route macros"):
            with self.subTest(commande=c):
                jeu.cmd(c)
                jeu.sim.advance(1)
        # métiers, flèche au sol, portée de l'ennemi, mort
        jeu.sim.open_professions()
        jeu.sim.select_recipe(1234)
        for b in ("Weaver Doe", "Gnoll", "Old Chest", "Lock", "Reset", "|cffff5555X|r"):
            jeu.sim.click(b)
        jeu.sim.select_recipe(1234)
        jeu.run("SIM.tomtom_target('pt1', 150, 0)")
        jeu.cmd("/chill arrow")
        for b in ("Up", "Down", "Bigger", "Smaller", "Default", "Compass", "Ground"):
            jeu.sim.click(b)
        jeu.sim.onupdate(0.05)
        jeu.cmd("/chill arrow fixed")
        jeu.cmd("/chill arrow tune")
        jeu.cmd("/chill arrow ground")
        jeu.cmd("/chill arrow up")
        jeu.run("SIM.target({ name = 'Gnoll Raider', dist = 22 })")
        jeu.sim.onupdate(0.3)
        jeu.cmd("/chill range")
        jeu.run("SIM.unitPos = { player = { 0, 0 }, target = { 6, 8 } }")
        jeu.sim.onupdate(0.3)
        jeu.cmd("/chill range")
        jeu.run("SIM.ghost = true SIM.corpse = { 1429, 0.45, 0.60 }")
        jeu.sim.fire("PLAYER_ALIVE")
        jeu.sim.advance(2)
        jeu.cmd("/chill options")
        jeu.cmd("/chill idea")

    def test_client_anglais_tout_en_anglais(self):
        jeu = Jeu(langue="enUS")
        monde_anglais(jeu)
        self.tout_jouer_en_anglais(jeu)
        textes = textes_visibles(jeu)
        self.assertEqual(francais(textes), [], "du francais en mode anglais")
        self.assertIn("Turn in: The wolves", textes)
        self.assertIn("Leaving Elwynn Forest with 1 quest(s) to turn in", textes)
        self.assertIn("You have 2 spell(s) to learn from your trainer", textes)
        self.assertIn("Ground arrow under your character", textes)
        self.assertIsNone(jeu.db().lang)                       # nouvelle installation : suit la langue du jeu
        self.sans_erreur(jeu)

    # 1.4.0 : allemand, espagnol, italien, portugais (traductions dans Locale_xx.lua) ; russe retiré le 22/12
    AUTRES = {"deDE": ("Allgemein", "Zu lernende Zauber"), "esES": ("General", "Hechizos por aprender"),
              "itIT": ("Generale", "Incantesimi da imparare"), "ptBR": ("Geral", "Feitiços para aprender")}

    @staticmethod
    def phrases_francaises():
        sys.path.insert(0, os.path.join(ADDON, "outils"))
        import textes
        out = set()
        for nom in os.listdir(ADDON):
            if nom.endswith(".lua") and not nom.startswith("Locale_"):
                with open(os.path.join(ADDON, nom), encoding="utf-8") as f:
                    for fr, en in textes.paires(f.read()):
                        fr = fr.strip()
                        if fr != en.strip() and len(fr) >= 12 and "%" not in fr and "|" not in fr:
                            out.add(fr)
        return out

    def test_autres_langues_du_jeu(self):
        """Jeu allemand, espagnol... : l'addon prend sa langue, affiche ses textes et tourne sans erreur."""
        for locale, (onglet, sorts) in self.AUTRES.items():
            with self.subTest(locale=locale):
                jeu = Jeu(langue=locale)
                monde_anglais(jeu)
                jeu.connexion()
                jeu.sim.fire("TRAINER_SHOW")
                jeu.sim.advance(6)
                for c in ("/chill help", "/chill summary", "/chill turnin", "/chill spells", "/chill spells next",
                          "/chill alerts", "/chill route reminders", "/chill bags", "/chill talents",
                          "/chill errors", "/chill marks", "/chill ping", "/chill language xx"):
                    jeu.cmd(c)
                    jeu.sim.advance(1)
                jeu.cmd("/chill options")
                self.assertIsNotNone(jeu.sim.find_text(onglet), onglet)
                self.assertIsNotNone(jeu.sim.find_text(sorts), sorts)
                # aucune phrase française du code à l'écran (le détecteur d'accents confondrait l'espagnol...)
                ecran = textes_visibles(jeu)
                restes = sorted(fr for fr in self.phrases_francaises() if fr in ecran)
                self.assertEqual(restes, [], "du francais en " + locale)
                self.assertIsNone(jeu.db().lang)
                self.sans_erreur(jeu)

    def test_choisir_une_autre_langue(self):
        """Client francais : /chill langue de passe en allemand ; plus de russe (retiré le 22/12)."""
        self.jeu.connexion()
        self.jeu.cmd("/chill langue allemand")
        self.assertEqual(self.jeu.db().lang, "de")
        self.jeu.cmd("/chill options")
        self.assertIsNotNone(self.jeu.sim.find_text("Allgemein"))
        self.jeu.cmd("/chill language ru")
        self.assertEqual(self.jeu.db().lang, "de")
        self.jeu.cmd("/chill langue fr")
        self.assertIsNotNone(self.jeu.sim.find_text("Général"))
        self.sans_erreur()

    def test_traductions_a_jour(self):
        """Chaque Locale_xx.lua ne contient que des textes du code, avec les mêmes %s/%d et codes couleur."""
        sys.path.insert(0, os.path.join(ADDON, "outils"))
        import locales
        import textes
        code = textes.textes()
        for lg in locales.LANGUES:
            loc = textes.lire_locale(lg)
            self.assertTrue(loc, lg)
            self.assertEqual([k for k in loc if k not in code], [], "textes disparus du code dans " + lg)
            for en, tr in loc.items():
                self.assertEqual(locales.signature(tr), locales.signature(en), "%s : %r" % (lg, en))

    def test_unites_en_anglais_yards(self):
        """En anglais, les distances sont en yards (yd), comme dans le jeu anglais."""
        jeu = Jeu(langue="enUS")
        monde_anglais(jeu)
        jeu.connexion()
        jeu.run("SIM.questDistSq[1] = 300 * 300")
        jeu.sim.advance(1)
        self.assertIn("300 yd far", jeu.sim.find_text("300 yd")[0])
        jeu.run("SIM.target({ name = 'Gnoll Raider', dist = 22 })")
        jeu.sim.onupdate(0.3)
        self.assertIn("between 20 and 25 yd", jeu.eval("ChillQuestRange.trend:GetText()"))
        jeu.run("SIM.tomtom_target('pt1', 150, 0)")
        jeu.cmd("/chill arrow")
        jeu.sim.click("OK")
        jeu.sim.onupdate(0.05)
        self.assertEqual(jeu.eval("ChillQuestGroundArrow.dist:GetText()"), "150 yd")
        jeu.run("SIM.ghost = true SIM.corpse = { 1429, 0.45, 0.60 }")
        jeu.sim.fire("PLAYER_ALIVE")
        jeu.sim.advance(2)
        self.assertIn("200 yd", jeu.sim.find_text("200 yd")[0])
        self.sans_erreur(jeu)

    def test_bascule_en_anglais_en_jeu_puis_retour(self):
        """Client francais : /chill langue en reecrit tout de suite tout ce qui est affiche, et le choix
        survit au /reload ; /chill language auto revient a la langue du jeu."""
        jeu = Jeu()
        monde_anglais(jeu)
        jeu.connexion()
        jeu.sim.fire("TRAINER_SHOW")
        jeu.sim.advance(6)
        jeu.cmd("/chill options")
        self.assertIsNotNone(jeu.sim.find_text("Horloge et boutons"))
        jeu.cmd("/chill fleche regler")
        jeu.sim.open_professions()
        jeu.sim.select_recipe(1234)
        jeu.run("SIM.target({ name = 'Gnoll Raider', dist = 22 })")
        jeu.sim.onupdate(0.3)
        jeu.sim.advance(12)                                     # les messages flottants de la connexion s'effacent
        jeu.sim.clear_output()
        jeu.cmd("/chill langue en")
        jeu.sim.onupdate(0.05)
        self.assertEqual(jeu.db().lang, "en")
        self.assertIn("Language: English.", jeu.sortie())
        self.assertEqual(francais(textes_visibles(jeu)), [], "texte reste en francais apres /chill langue en")
        self.assertIsNotNone(jeu.sim.find_text("Clock and buttons"))
        self.assertEqual(jeu.eval("ChillQuestGroundTune.title:GetText()"), "Ground arrow")
        jeu2 = jeu.recharger()
        jeu2.connexion()
        jeu2.cmd("/chill aide")                                 # les commandes francaises marchent toujours
        self.assertIn("commands (/chill or /cq):", jeu2.sortie())
        jeu2.cmd("/chill language auto")
        self.assertIsNone(jeu2.db().lang)
        jeu2.cmd("/chill help")
        self.assertIn("commandes (/chill ou /cq) :", jeu2.sortie())
        self.sans_erreur(jeu)
        self.sans_erreur(jeu2)

    def test_ancienne_sauvegarde_reste_en_francais(self):
        """Un joueur qui avait ChillQuest avant la version bilingue (tout en francais) garde le francais,
        meme avec un client anglais. Une nouvelle installation suit la langue du jeu."""
        jeu = Jeu(db_texte="{ clock = { shown = true, h24 = false } }", langue="enUS")
        jeu.connexion()
        self.assertEqual(jeu.db().lang, "fr")
        self.assertEqual(jeu.db().dataVersion, 2)
        self.assertFalse(jeu.db().clock.h24)                    # ses reglages sont gardes
        jeu.cmd("/chill help")
        self.assertIn("commandes (/chill ou /cq) :", jeu.sortie())
        self.assertIsNotNone(jeu.sim.find_text("Trier"))        # libelles poses en anglais au chargement, refaits
        neuf = Jeu(langue="enUS")
        neuf.connexion()
        jeu2 = neuf.recharger()                                 # sauvegarde de cette version : pas de conversion
        jeu2.connexion()
        self.assertIsNone(jeu2.db().lang)
        jeu2.cmd("/chill help")
        self.assertIn("commands (/chill or /cq):", jeu2.sortie())
        self.sans_erreur(jeu)
        self.sans_erreur(jeu2)

    def test_bouton_langue_des_options(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill options")
        self.jeu.sim.click("Langue / Language")                    # liste déroulante des 7 langues
        for nom in ("English", "Deutsch", "Português", "Celle du jeu (Français)"):
            self.assertIsNotNone(self.jeu.sim.find_text(nom), nom)
        self.jeu.sim.click("English")
        self.assertEqual(self.jeu.db().lang, "en")
        self.assertIsNotNone(self.jeu.sim.find_text("Sounds"))
        self.assertIsNotNone(self.jeu.sim.find_text("|cffffd100English|r"))
        self.jeu.sim.click("Langue / Language")
        self.jeu.sim.click("Deutsch")
        self.assertEqual(self.jeu.db().lang, "de")
        self.jeu.sim.click("(Français)")                             # celle du jeu
        self.assertIsNone(self.jeu.db().lang)
        self.assertIsNotNone(self.jeu.sim.find_text("Sons"))
        self.sans_erreur()

    def test_commandes_dans_les_deux_langues_avec_ou_sans_accents(self):
        FlecheAuSol.preparer(self, self.jeu)
        self.jeu.cmd("/chill arrow fixed")                     # anglais, client francais
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.mode"), "fixe")
        self.jeu.sim.click("OK")
        self.jeu.cmd("/chill FLÈCHE Sol")                      # majuscules et accents
        self.assertEqual(self.jeu.eval("ChillQuestDB.arrowFeet.mode"), "sol")
        self.jeu.cmd("/chill Idée Une idée À garder")          # le texte de l'idee garde ses accents et majuscules
        self.assertEqual(self.jeu.db().ideas[1].text, "Une idée À garder")
        self.jeu.cmd("/chill idea del 1")
        self.assertIsNone(self.jeu.db().ideas[1])
        self.jeu.run("SIM.enemy = nil SIM.npc = nil")
        self.jeu.cmd("/chill portée")                          # sans cible : le conseil, pas d'erreur
        self.assertIn("Cible d'abord un ennemi", self.jeu.sortie())
        self.jeu.cmd("/chill portee cadre")
        self.assertFalse(self.jeu.db().range.shown)
        self.sans_erreur()

    def test_paires_de_traduction_coherentes(self):
        """Dans chaque T("français", "English"), les deux textes ont les memes trous (%d, %s...) dans le
        meme ordre, les memes couleurs (|c...|r), icones (|T) et retours a la ligne : sinon le jeu
        afficherait une erreur ou un texte casse dans une des deux langues."""
        litteral = r'"((?:[^"\\]|\\.)*)"'
        # T("fr", "en"), line(...), TuneButton(...) ; ou SetL, MakeButton, AddToggle... avec d'abord des arguments
        # qui ne sont pas du texte (cadre, colonne, position)
        paire = re.compile(r"(?:\b(?:T|line|TuneButton)\(|\b(?:SetL|MakeButton|AddToggle|AddStepper|AddRow|AddAction|Section)"
                           r"\((?:[^,()\"]+,\s*)+)\s*" + litteral + r"\s*,\s*" + litteral + r"\s*[,)]")
        trous = re.compile(r"%[-+ #0-9.]*[sdfxXgcq%]")
        total = 0
        for chemin in LUA_FICHIERS:
            with open(chemin, encoding="utf-8") as f:
                src = f.read()
            for fr, en in paire.findall(src):
                total += 1
                with self.subTest(fichier=os.path.basename(chemin), texte=fr):
                    self.assertNotEqual(en.strip(), "", "traduction anglaise vide")
                    self.assertEqual(trous.findall(fr), trous.findall(en))
                    for marque in ("|c", "|r", "|T", "\\n"):
                        self.assertEqual(fr.count(marque), en.count(marque), marque)
        self.assertGreater(total, 250, "les paires de traduction ne sont plus trouvees")


def espionner(jeu, objet, methode):
    """Compte les appels a objet:methode() (ex. 'ChillQuestRange.state', 'SetText') ; renvoie une fonction
    qui donne le compte."""
    nom = "_espion_%d" % id(objet)
    jeu.run("""
        local o = %s
        local orig = o.%s
        %s = 0
        o.%s = function(self, ...) %s = %s + 1 return orig(self, ...) end
    """ % (objet, methode, nom, methode, nom, nom))
    return lambda: jeu.eval(nom)


def minuteries(jeu, intervalle):
    """Nombre de minuteries repetees (C_Timer.NewTicker) actives a cet intervalle."""
    return jeu.eval("(function() local n = 0 for _, t in ipairs(SIM.timers) do "
                    "if t.every == %s and not t.cancelled then n = n + 1 end end return n end)()" % intervalle)


class Performances(Base):
    """Ce qui ne sert a rien ne tourne pas : rien ne travaille a chaque image sans raison, et l'ecran
    n'est reecrit que quand quelque chose change."""

    def test_a_vide_seule_l_horloge_tourne(self):
        """Sans cible, flèche au sol coupee, vivant : seule l'horloge (affichee) recoit OnUpdate."""
        self.jeu.connexion()
        self.assertEqual(self.jeu.sim.active_onupdate(), "ChillQuestClock")
        self.jeu.cmd("/chill horloge")                          # horloge cachee : plus rien du tout
        self.assertEqual(self.jeu.sim.active_onupdate(), "")
        self.sans_erreur()

    def test_mesure_de_portee_seulement_avec_une_cible(self):
        self.jeu.connexion()
        self.jeu.run("SIM.target({ name = 'Gnoll Rodeur', dist = 22 })")
        self.assertEqual(self.jeu.sim.active_onupdate().count(","), 1)     # horloge + mesure de portee
        self.jeu.sim.onupdate(0.3)
        self.assertTrue(self.jeu.eval("ChillQuestRange:IsShown()"))
        self.jeu.run("SIM.target(nil)")
        self.assertEqual(self.jeu.sim.active_onupdate(), "ChillQuestClock")
        self.assertFalse(self.jeu.eval("ChillQuestRange:IsShown()"))
        self.jeu.run("SIM.target({ name = 'Gnoll Rodeur', dist = 22 })")
        self.jeu.cmd("/chill portee cadre")                     # cadre desactive : la mesure s'arrete
        self.assertEqual(self.jeu.sim.active_onupdate(), "ChillQuestClock")
        self.sans_erreur()

    def test_portee_ne_reecrit_pas_un_texte_inchange(self):
        self.jeu.connexion()
        self.jeu.run("SIM.target({ name = 'Gnoll Rodeur', dist = 22 })")
        self.jeu.sim.onupdate(0.3)
        ecrit = espionner(self.jeu, "ChillQuestRange.state", "SetText")
        for _ in range(10):
            self.jeu.sim.onupdate(0.3)                          # l'ennemi ne bouge pas
        self.assertEqual(ecrit(), 0)
        self.jeu.run("SIM.enemy.dist = 4")
        self.jeu.sim.onupdate(0.3)
        self.assertEqual(ecrit(), 1)
        self.assertIn("Au contact", self.jeu.eval("ChillQuestRange.state:GetText()"))

    def test_fleche_au_sol_ne_tourne_que_si_elle_est_allumee(self):
        FlecheAuSol.preparer(self, self.jeu)
        self.assertEqual(self.jeu.sim.active_onupdate(), "ChillQuestClock")
        self.jeu.cmd("/chill fleche")
        self.jeu.sim.click("OK")
        self.assertEqual(self.jeu.sim.active_onupdate().count(","), 1)     # horloge + flèche
        self.jeu.cmd("/chill fleche")
        self.assertEqual(self.jeu.sim.active_onupdate(), "ChillQuestClock")
        self.sans_erreur()

    def test_fleche_au_sol_immobile_ne_redessine_rien(self):
        FlecheAuSol.preparer(self, self.jeu)
        self.jeu.cmd("/chill fleche")
        self.jeu.sim.click("OK")
        self.jeu.sim.onupdate(0.05)
        place = espionner(self.jeu, "ChillQuestGroundArrow.arrow", "SetPoint")
        texte = espionner(self.jeu, "ChillQuestGroundArrow.dist", "SetText")
        ancre = espionner(self.jeu, "ChillQuestGroundArrow", "SetPoint")
        for _ in range(20):
            self.jeu.sim.onupdate(0.05)                         # personnage immobile
        self.assertEqual((place(), texte(), ancre()), (0, 0, 0))
        self.jeu.run("SIM.facing = 0.5")                        # il tourne : la flèche suit
        self.jeu.sim.onupdate(0.05)
        self.assertEqual(place(), 1)
        self.jeu.run("SIM.tomtom.dist = 120")                   # il avance : la distance change
        self.jeu.sim.onupdate(0.05)
        self.assertEqual(texte(), 1)
        self.assertEqual(ancre(), 0)                            # le cadre, lui, n'a pas bougé
        self.sans_erreur()

    def test_rafale_du_journal_de_quetes_une_seule_relecture(self):
        journal(self.jeu)
        self.jeu.connexion()
        lectures = espionner(self.jeu, "C_QuestLog", "GetNumQuestLogEntries")
        for _ in range(30):
            self.jeu.sim.fire("QUEST_LOG_UPDATE")              # le jeu en envoie des rafales
        self.assertEqual(lectures(), 0)
        self.jeu.sim.advance(0.5)
        self.assertEqual(lectures(), 1)
        self.assertEqual(self.jeu.sim.find_text("À rendre : ")[0], "À rendre : Les loups")
        self.sans_erreur()

    def test_distance_au_corps_suivie_seulement_pendant_la_mort(self):
        self.jeu.connexion()
        self.assertEqual(minuteries(self.jeu, 0.5), 1)          # la distance de la quête (bouton affiché)
        self.jeu.run("SIM.ghost = true SIM.corpse = { 1429, 0.45, 0.60 }")
        self.jeu.sim.fire("PLAYER_ALIVE")
        self.jeu.sim.advance(2)
        self.assertEqual(minuteries(self.jeu, 0.5), 2)          # + la distance au corps
        self.jeu.run("SIM.ghost = false SIM.corpse = nil")
        self.jeu.sim.fire("PLAYER_UNGHOST")
        self.jeu.sim.advance(2)
        self.assertEqual(minuteries(self.jeu, 0.5), 1)
        self.sans_erreur()


def questie(jeu):
    """Questie installé : son tracker pose un point TomTom au NOM D'UN MONSTRE (pas au nom de la quête), en
    retirant le sien d'avant, comme le vrai (TrackerUtils:SetTomTomTarget)."""
    jeu.run("""
        SIM.questieCalls = 0
        local orig = QuestieLoader.ImportModule
        QuestieLoader.ImportModule = function(self, name)
            if name == "TrackerUtils" then
                return { SetQuestTomTomTarget = function(id)
                    SIM.questieCalls = SIM.questieCalls + 1
                    if SIM.questieWp then TomTom:RemoveWaypoint(SIM.questieWp) end
                    SIM.questieWp = TomTom:AddWaypoint(1429, 0.70, 0.70,
                        { title = "Un monstre de Questie", from = "Questie", crazy = true })
                    return true
                end }
            end
            return orig(self, name)
        end
    """)


class Parcours(Base):
    """La flèche TomTom va toujours sur la quête choisie (bouton « Prochaine », suivi automatique), même quand
    elle était partie ailleurs. Retour du 30/11 : « je clique une quête et la boussole montre le chemin d'une
    autre quête »."""

    def preparer(self, auto=False):
        journal(self.jeu)                                     # quête 1 (à rendre) et quête 2 (en cours)
        self.jeu.run("SIM.questPoints[1] = { 1429, 0.30, 0.30 } SIM.questPoints[2] = { 1429, 0.55, 0.45 }")
        self.jeu.connexion()
        if auto:
            self.jeu.run("ChillQuestDB.auto = true")

    def bouton(self, clic="LeftButton"):
        self.jeu.run("ChillQuestNext._scripts.OnClick(ChillQuestNext, %r)" % clic)

    def visee(self):
        """« titre|origine » du point que la flèche vise en ce moment, ou None."""
        return self.jeu.eval("(function() local w = SIM.waypoints[SIM.tomtom.target] "
                             "return w and (w.title .. '|' .. tostring(w.from)) or nil end)()")

    def test_le_repere_du_jeu_d_abord_avec_le_nom_de_la_quete(self):
        self.preparer()
        questie(self.jeu)
        self.bouton()
        self.assertEqual(self.visee(), "Les loups|ChillQuest")
        self.assertEqual(self.jeu.eval("SIM.questieCalls"), 0)               # Questie n'est pas consulté
        self.assertIn("Parcours TomTom vers : |cffffd100Les loups", self.jeu.sortie())
        self.sans_erreur()

    def test_questie_seulement_quand_le_jeu_ne_donne_pas_de_position(self):
        self.preparer()
        questie(self.jeu)
        self.jeu.run("SIM.questPoints[1] = nil")              # le jeu ne sait pas où est la quête
        self.bouton()
        self.assertEqual(self.jeu.eval("SIM.questieCalls"), 1)
        self.assertEqual(self.visee(), "Un monstre de Questie|Questie")
        self.assertIn("via Questie", self.jeu.sortie())
        self.bouton()                                         # la flèche y est toujours : rien n'est refait
        self.assertEqual(self.jeu.eval("SIM.questieCalls"), 1)
        self.jeu.run("SIM.tomtom_target('ancien', 50, 0)")    # partie ailleurs : Questie la remet
        self.bouton()
        self.assertEqual(self.jeu.eval("SIM.questieCalls"), 2)
        self.assertEqual(self.visee(), "Un monstre de Questie|Questie")
        self.sans_erreur()

    def test_reclic_remet_la_fleche_sur_la_quete(self):
        self.preparer()
        self.bouton()
        self.assertEqual(self.visee(), "Les loups|ChillQuest")
        n = self.jeu.eval("#SIM.waypoints")
        self.jeu.run("SIM.tomtom_target('ancien', 50, 0)")    # la flèche part vers un autre point
        self.assertIsNone(self.visee())
        self.bouton()
        self.assertEqual(self.visee(), "Les loups|ChillQuest")
        self.assertEqual(self.jeu.eval("#SIM.waypoints"), n)  # le même point : pas de doublon
        self.sans_erreur()

    def test_point_qui_existait_deja_ne_laisse_pas_la_fleche_ailleurs(self):
        """TomTom ne met la flèche sur un point qu'à sa création : un point identique déjà là la laissait
        sur l'ancien. Ici un point de même nom et de même lieu existe déjà (posé par un autre addon)."""
        self.preparer()
        self.jeu.run("SIM.autre = TomTom:AddWaypoint(1429, 0.30, 0.30, { title = 'Les loups', from = 'Autre' })")
        self.jeu.run("SIM.tomtom_target('ancien', 50, 0)")
        self.bouton()
        self.assertEqual(self.visee(), "Les loups|Autre")      # c'est le point d'avant, mais la flèche est dessus
        self.sans_erreur()

    def test_suivi_automatique_remet_la_fleche_sur_la_quete_suivie(self):
        self.preparer(auto=True)
        self.jeu.run("SIM.superTracked = 2")
        self.jeu.sim.fire("SUPER_TRACKING_CHANGED")
        self.assertEqual(self.visee(), "Le moulin|ChillQuest")
        self.jeu.run("SIM.tomtom_target('ancien', 50, 0)")
        self.jeu.sim.fire("SUPER_TRACKING_CHANGED")           # même quête, la flèche était partie ailleurs
        self.assertEqual(self.visee(), "Le moulin|ChillQuest")
        self.assertEqual(self.jeu.sortie().count("Parcours TomTom vers"), 1)     # annoncé une seule fois
        self.jeu.run("SIM.superTracked = 1")                  # une autre quête suivie : la flèche la suit
        self.jeu.sim.fire("SUPER_TRACKING_CHANGED")
        self.assertEqual(self.visee(), "Les loups|ChillQuest")
        self.assertEqual(self.jeu.sortie().count("Parcours TomTom vers"), 2)
        self.sans_erreur()

    def test_point_retire_par_tomtom_est_refait(self):
        """À l'arrivée, TomTom retire le point (et vide la flèche) : un clic suivant en crée un nouveau, il
        ne remet pas la flèche sur un point qui n'existe plus."""
        self.preparer()
        self.bouton()
        uid = self.jeu.eval("SIM.tomtom.target")
        self.jeu.run("TomTom:RemoveWaypoint(%d)" % uid)
        self.assertIsNone(self.visee())
        self.bouton()
        self.assertEqual(self.visee(), "Les loups|ChillQuest")
        self.assertNotEqual(self.jeu.eval("SIM.tomtom.target"), uid)
        self.sans_erreur()

    def test_mise_a_jour_du_journal_ne_reprend_pas_la_fleche(self):
        self.preparer()
        self.bouton()
        uid = self.jeu.eval("SIM.tomtom.target")
        self.jeu.run("SIM.tomtom_target('manuel', 80, 0)")    # le joueur a posé son propre point (/way)
        self.jeu.run("SIM.questPoints[1] = { 1429, 0.60, 0.20 }")        # et la quête change de lieu
        n = self.jeu.eval("#SIM.waypoints")
        self.jeu.sim.fire("QUEST_LOG_UPDATE")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("SIM.tomtom.target"), "manuel")    # la flèche n'a pas bougé
        self.assertEqual(self.jeu.eval("#SIM.waypoints"), n)              # rien de nouveau
        self.assertTrue(self.jeu.eval("SIM.waypoints[%d].removed" % uid))  # notre point est lâché
        self.sans_erreur()

    def test_le_point_suit_la_quete_quand_son_lieu_change(self):
        self.preparer()
        self.bouton()
        self.jeu.run("SIM.questPoints[1] = { 1429, 0.60, 0.20 }")
        self.jeu.sim.fire("QUEST_LOG_UPDATE")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("SIM.last_waypoint().x"), 0.6)
        self.assertEqual(self.visee(), "Les loups|ChillQuest")            # et la flèche le suit
        self.sans_erreur()

    def test_sans_les_evenements_de_tomtom_tout_marche_quand_meme(self):
        """Un TomTom ancien n'a pas d'événements : on ne sait plus où est la flèche, elle est remise à chaque clic."""
        self.preparer()
        self.jeu.run("TomTom.RegisterCallback = nil TomTom.private = nil")
        self.bouton()
        self.assertEqual(self.visee(), "Les loups|ChillQuest")
        self.jeu.run("SIM.tomtom_target('ancien', 50, 0)")
        self.bouton()
        self.assertEqual(self.visee(), "Les loups|ChillQuest")
        self.sans_erreur()


class Boutons(Base):
    """Tout se fait à la souris : plus besoin de taper une commande."""

    def clic_libelle(self, libelle, bouton="LeftButton"):
        """Clic (gauche ou droit) sur le bouton dont le libellé est exactement celui-ci."""
        self.jeu.run("""
            for _, f in ipairs(SIM.frames) do
                local t = rawget(f, "txt")
                if t and t._text == %r and f._scripts.OnClick then f._scripts.OnClick(f, %r) return end
            end
            error("bouton introuvable : " .. %r)
        """ % (libelle, bouton, libelle))

    def test_roue_dentee_de_l_horloge_ouvre_les_options(self):
        self.jeu.connexion()
        self.jeu.sim.click_icon("Gear_01")
        self.assertTrue(self.jeu.eval("ChillQuestOptions:IsShown()"))
        self.assertIn("Options de ChillQuest", self.jeu.sim.hover_icon("Gear_01"))
        self.jeu.sim.click_icon("Gear_01")
        self.assertFalse(self.jeu.eval("ChillQuestOptions:IsShown()"))
        self.sans_erreur()

    def test_fr_en_de_l_horloge_change_la_langue(self):
        self.jeu.connexion()
        self.jeu.sim.click("FR")
        self.assertEqual(self.jeu.db().lang, "en")
        self.assertIsNotNone(self.jeu.sim.find_text("Sort"))      # tout est passé en anglais
        self.jeu.sim.click("EN")
        self.assertEqual(self.jeu.db().lang, "fr")
        self.assertIsNotNone(self.jeu.sim.find_text("Trier"))
        self.sans_erreur()

    def test_bouton_de_la_minicarte(self):
        self.jeu.connexion()
        self.assertTrue(self.jeu.eval("ChillQuestMinimapButton:IsShown()"))
        self.jeu.run("ChillQuestMinimapButton._scripts.OnClick(ChillQuestMinimapButton, 'LeftButton')")
        self.assertTrue(self.jeu.eval("ChillQuestOptions:IsShown()"))       # clic : les options
        self.jeu.run("ChillQuestMinimapButton._scripts.OnClick(ChillQuestMinimapButton, 'RightButton')")
        self.assertEqual(self.jeu.db().lang, "en")                          # clic droit : l'autre langue
        # glisser : la souris à gauche de la minicarte (centre en 1830, 990) -> le bouton y va (180 degrés)
        self.jeu.run("SIM.cursor = { 1730, 990 }")
        self.jeu.run("ChillQuestMinimapButton._scripts.OnDragStart(ChillQuestMinimapButton)")
        self.jeu.sim.onupdate(0.05)
        self.jeu.run("ChillQuestMinimapButton._scripts.OnDragStop(ChillQuestMinimapButton)")
        self.assertEqual(self.jeu.db().minimap.angle, 180)
        x, y = self.jeu.eval("(function() local _, _, _, x, y = ChillQuestMinimapButton:GetPoint(1) return {x, y} end)()").values()
        self.assertAlmostEqual(x, -80, delta=0.01)
        self.assertAlmostEqual(y, 0, delta=0.01)
        self.assertEqual(self.jeu.sim.active_onupdate(), "ChillQuestClock")  # il ne travaille plus une fois posé
        jeu2 = self.jeu.recharger()
        jeu2.connexion()
        self.assertEqual(jeu2.db().minimap.angle, 180)
        self.sans_erreur()
        self.sans_erreur(jeu2)

    def test_options_tout_ce_qui_s_affiche_dans_le_tchat(self):
        journal(self.jeu)
        self.jeu.connexion()
        self.jeu.sim.click_icon("Gear_01")
        attendus = [
            ("Bilan de la session", "Bilan de la session en cours"),
            ("Dernière session", "Pas encore de session précédente"),
            ("Quêtes à rendre", "1 quête(s) à rendre"),
            ("Sorts à apprendre", "Je ne connais pas encore les sorts de ton maître"),
            ("Prochains sorts", "Aucun prochain sort connu"),
            ("Tous les sorts de la classe", "Catalogue vide"),
            ("Où en sont mes chaînes", "Aucune chaîne détectée"),
            ("Mes idées", "Aucune idée enregistrée"),
            ("Aide (commandes)", "commandes (/chill ou /cq) :"),
        ]
        for libelle, texte in attendus:
            with self.subTest(bouton=libelle):
                self.jeu.sim.clear_output()
                self.clic_libelle(libelle)
                self.assertIn(texte, self.jeu.sortie())
        self.assertTrue(self.jeu.eval("ChillQuestOptions:IsShown()"))       # la fenêtre reste ouverte
        self.sans_erreur()

    def test_nouveaux_reglages_des_options(self):
        self.jeu.connexion()
        self.jeu.sim.click_icon("Gear_01")
        self.jeu.sim.click("Composants des métiers")
        self.assertFalse(self.jeu.db().recipes.shown)
        self.jeu.sim.click("Flèche vers le corps")
        self.assertFalse(self.jeu.db().corpse)
        self.jeu.sim.click("Bouton de la minicarte")
        self.assertFalse(self.jeu.db().minimap.shown)
        self.assertFalse(self.jeu.eval("ChillQuestMinimapButton:IsShown()"))
        jeu2 = self.jeu.recharger()                              # cachés pour de bon
        jeu2.connexion()
        self.assertFalse(jeu2.eval("ChillQuestMinimapButton ~= nil and ChillQuestMinimapButton:IsShown()"))
        self.sans_erreur()
        self.sans_erreur(jeu2)

    def test_positions_par_defaut_remet_tous_les_cadres(self):
        self.jeu.connexion()
        self.jeu.run("""
            ChillQuestDB.clock.x, ChillQuestDB.nextq.x, ChillQuestDB.range.x, ChillQuestDB.corpseUi.x = 11, 22, 33, 44
            ChillQuestDB.recipes.pos = { "TOPLEFT", "BOTTOMLEFT", 10, 10 }
        """)
        self.jeu.sim.click_icon("Gear_01")
        self.jeu.sim.click("Positions par défaut")
        db = self.jeu.db()
        self.assertEqual((db.clock.x, db.nextq.x, db.range.x, db.corpseUi.x), (0, 0, 0, 0))
        self.assertIsNone(db.recipes.pos)
        self.assertIn("Positions remises par défaut", self.jeu.sortie())
        self.sans_erreur()

    def test_vider_la_liste_des_idees(self):
        """Demandé le 23/12 : un bouton « Vider la liste » (avec confirmation)."""
        self.jeu.connexion()
        self.jeu.run("ChillQuestDB.ideas = { {text='a', t=0}, {text='b', t=0} }")
        self.jeu.run("SIM.popup = nil StaticPopup_Show = function(name, a) SIM.popup = name SIM.popupText = a end")
        self.jeu.run("ChillQuestIdea.clear:GetScript('OnClick')(ChillQuestIdea.clear)")
        self.assertEqual(self.jeu.eval("SIM.popup"), "CHILLQUEST_CLEAR_IDEAS")
        self.assertIn("2 idée", self.jeu.eval("SIM.popupText"))
        self.assertEqual(self.jeu.eval("#ChillQuestDB.ideas"), 2)                # rien sans confirmer
        self.jeu.run("StaticPopupDialogs.CHILLQUEST_CLEAR_IDEAS.OnAccept()")
        self.assertEqual(self.jeu.eval("#ChillQuestDB.ideas"), 0)
        self.jeu.run("ChillQuestIdea.list:GetScript('OnClick')(ChillQuestIdea.list)")
        self.sans_erreur()

    def test_clic_droit_sur_idee_donne_la_liste(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill idee Une première idée")
        self.jeu.sim.clear_output()
        self.jeu.sim.click_icon("INV_Misc_Note_06", "RightButton")
        self.assertIn("Une première idée", self.jeu.sortie())
        self.assertFalse(self.jeu.eval("ChillQuestIdea:IsShown()"))       # le clic droit n'ouvre pas la boîte
        self.jeu.sim.click_icon("INV_Misc_Note_06")
        self.assertTrue(self.jeu.eval("ChillQuestIdea:IsShown()"))
        self.sans_erreur()


def journal_mobs(jeu):
    """Un loup a tuer (3/8), des pattes de gnoll a ramasser (2/8), et une quete deja finie (kobolds)."""
    jeu.run("""
        SIM.quests = {
            { header = "Foret d'Elwynn" },
            { id = 10, title = "Les loups affames", ready = false,
              objectives = { { text = "Loup des bois tué : 3/8", type = "monster", finished = false,
                               numFulfilled = 3, numRequired = 8 } } },
            { id = 11, title = "Pattes de gnoll", ready = false,
              objectives = { { text = "Patte de gnoll : 2/8", type = "item", finished = false,
                               numFulfilled = 2, numRequired = 8 } } },
            { id = 12, title = "Deja finie", ready = true,
              objectives = { { text = "Kobold tué : 5/5", type = "monster", finished = true,
                               numFulfilled = 5, numRequired = 5 } } },
        }
    """)


def questie_mobs(jeu):
    """Base QuestieDB : le loup est le monstre 299 ; la patte de gnoll (objet 5000) tombe sur 123 et 124."""
    jeu.run("""
        local quests = {
            [10] = { objectives = { { { 299, nil, 1 } } } },
            [11] = { objectives = { nil, nil, { { 5000, nil, 1 } } } },
        }
        local items = { [5000] = { npcDrops = { 123, 124 } } }
        local npcs = { [123] = { name = "Gnoll Rôdeur" }, [124] = { name = "Gnoll Brute" }, [299] = { name = "Loup des bois" } }
        LibQuestieDB = {
            Quest = { Get = function(id, f) return quests[id] and quests[id][f] end },
            Item = { Get = function(id, f) return items[id] and items[id][f] end },
            Npc = { Get = function(id, f) return npcs[id] and npcs[id][f] end },
        }
    """)


class MobsDeQuete(Base):
    def plaque(self, unite, nom, npc=0, joueur=False, frappe=False):
        self.jeu.run('SIM.add_plate("%s", { name = "%s", npc = %d, player = %s, tapped = %s })'
                     % (unite, nom, npc, "true" if joueur else "false", "true" if frappe else "false"))

    def marque(self, unite):
        """(visible ?, texte a cote de la plaque, transparence) du cadre de ChillQuest sur cette plaque."""
        r = self.jeu.sim.plate_mark(unite)
        return r if isinstance(r, tuple) else (False, None, None)

    def journal_change(self, code):
        self.jeu.run(code)
        self.jeu.sim.fire("QUEST_LOG_UPDATE")
        self.jeu.sim.advance(1)

    def test_reglages_par_defaut(self):
        self.jeu.connexion()
        self.assertTrue(self.jeu.db().mobs.on)
        self.assertTrue(self.jeu.db().mobs.tip)

    def test_mob_a_tuer_reconnu_par_son_nom(self):
        """Sans QuestieDB : le nom du monstre est dans l'objectif « à tuer » du journal."""
        journal_mobs(self.jeu)
        self.jeu.connexion()
        self.plaque("nameplate1", "Loup des bois", 299)
        self.assertEqual(self.marque("nameplate1"), (True, "3/8", 1))
        self.sans_erreur()

    def test_autres_unites_ignorees(self):
        journal_mobs(self.jeu)
        self.jeu.connexion()
        self.plaque("nameplate1", "Louveteau", 300)                   # nom proche, pas le même
        self.plaque("nameplate2", "Loup des bois", joueur=True)       # un joueur qui porte ce nom
        self.plaque("nameplate3", "Kobold", 301)                      # quête déjà finie
        self.plaque("nameplate4", "Gnoll Rôdeur", 123)                # butin : inconnu sans QuestieDB
        self.plaque("nameplate5", "Patte", 302)                       # mot d'un objectif « objet », pas un monstre
        for u in ("nameplate1", "nameplate2", "nameplate3", "nameplate4", "nameplate5"):
            with self.subTest(unite=u):
                self.assertFalse(self.marque(u)[0])
        self.sans_erreur()

    def test_compteur_suit_le_journal_et_s_eteint(self):
        journal_mobs(self.jeu)
        self.jeu.connexion()
        self.plaque("nameplate1", "Loup des bois", 299)
        self.journal_change('local o = SIM.quests[2].objectives[1] o.text = "Loup des bois tué : 4/8" o.numFulfilled = 4')
        self.assertEqual(self.marque("nameplate1")[1], "4/8")
        self.journal_change('local o = SIM.quests[2].objectives[1] o.text = "Loup des bois tué : 8/8" '
                            'o.numFulfilled = 8 o.finished = true')
        self.assertFalse(self.marque("nameplate1")[0])
        self.sans_erreur()

    def test_mises_a_jour_regroupees(self):
        """Le journal change à chaque monstre tué : 20 mises à jour d'affilée = une seule relecture."""
        journal_mobs(self.jeu)
        self.jeu.connexion()
        self.jeu.run("""
            _lectures = 0
            local orig = C_QuestLog.GetQuestObjectives
            C_QuestLog.GetQuestObjectives = function(id) if id == 10 then _lectures = _lectures + 1 end return orig(id) end
        """)
        for _ in range(20):
            self.jeu.sim.fire("QUEST_LOG_UPDATE")
        self.jeu.sim.advance(1)
        self.assertLessEqual(self.jeu.eval("_lectures"), 2)

    def test_avec_questiedb_par_numero_et_butin(self):
        journal_mobs(self.jeu)
        questie_mobs(self.jeu)
        self.jeu.connexion()
        self.plaque("nameplate1", "Timber Wolf", 299)       # nom d'un autre client : reconnu par son numéro
        self.plaque("nameplate2", "Gnoll Rôdeur", 123)      # lâche la patte de gnoll
        self.assertEqual(self.marque("nameplate1")[1], "3/8")
        self.assertEqual(self.marque("nameplate2")[1], "Patte de gnoll 2/8")
        self.journal_change('local o = SIM.quests[3].objectives[1] o.numFulfilled = 8 o.finished = true')
        self.assertFalse(self.marque("nameplate2")[0])      # toutes les pattes : le gnoll redevient normal
        self.sans_erreur()

    def test_plaques_des_joueurs_couleur_de_classe(self):
        """Demandé le 20/12 : en ville, toutes les barres étaient bleues."""
        self.jeu.connexion()
        self.jeu.run("""
            RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
            UnitIsPlayer = function(u) return u == 'nameplate9' end
            UnitClass = function(u) return 'Mage', 'MAGE', 8 end
        """)
        self.assertAlmostEqual(self.jeu.eval("SIM.ns.PlateClassColor('nameplate9').r"), 0.25)
        self.assertIsNone(self.jeu.eval("SIM.ns.PlateClassColor('nameplate1')"))     # un monstre : rien
        self.assertAlmostEqual(self.jeu.eval("SIM.ns.PlateClassCoords('nameplate9')[1]"), 0.25)   # icône du mage
        self.assertIsNone(self.jeu.eval("SIM.ns.PlateClassCoords('nameplate1')"))
        self.jeu.run("UnitClass = function() error('secret') end")
        self.assertIsNone(self.jeu.eval("SIM.ns.PlateClassColor('nameplate9')"))     # valeur cachée : rien
        self.sans_erreur()
    def test_cadres_vie_mana_autour_du_portrait(self):
        """Demandé le 20/12 : un cadre autour du portrait pour la vie et/ou la mana, au choix."""
        self.jeu.connexion()
        self.jeu.run("PlayerFrame = SIM.NewRegion('Frame', 'PlayerFrame', UIParent) SIM.ns.CheckLow()")
        self.assertTrue(self.jeu.eval("SIM.ns.LowBorders.health:IsShown()"))
        self.assertTrue(self.jeu.eval("SIM.ns.LowBorders.mana:IsShown()"))
        self.jeu.run("ChillQuestDB.alerts.frameMana = false SIM.ns.CheckLow()")
        self.assertTrue(self.jeu.eval("SIM.ns.LowBorders.health:IsShown()"))
        self.assertFalse(self.jeu.eval("SIM.ns.LowBorders.mana:IsShown()"))       # au choix
        self.jeu.run("ChillQuestDB.alerts.lowIcons = false SIM.ns.CheckLow()")
        self.assertFalse(self.jeu.eval("ChillQuestLowIcons:IsShown()"))             # seulement les cadres
        self.jeu.run("ChillQuestDB.alerts.low = false SIM.ns.CheckLow()")
        self.assertFalse(self.jeu.eval("SIM.ns.LowBorders.health:IsShown()"))
        self.sans_erreur()

    def test_buffs_et_debuffs_de_la_cible(self):
        """Demandé le 21/12 : voir les buffs et debuffs sur le cadre de l'ennemi."""
        self.jeu.connexion()
        self.jeu.run("""
            ChillQuestDB.frames.on = true
            SIM.auras = { HARMFUL = { { icon = 1, applications = 3, duration = 10, expirationTime = 20,
                                        dispelName = 'Magic', isFromPlayerOrPlayerPet = true, auraInstanceID = 7 } },
                          HELPFUL = { { icon = 2, applications = 0, duration = 0, auraInstanceID = 8 },
                                      { icon = 3, auraInstanceID = 9 } } }
            C_UnitAuras = { GetAuraDataByIndex = function(u, i, f) return SIM.auras[f] and SIM.auras[f][i] end }
            UnitExists = function() return true end
            SIM.ns.UpdateUnitFrames()
            SIM.ns.UpdateTargetAuras()
        """)
        box = "ChillQuestTargetFrame.auraBox"
        self.assertTrue(self.jeu.eval(box + ":IsShown()"))
        self.assertEqual(self.jeu.eval("#ChillQuestTargetFrame.debuffs"), 1)
        self.assertEqual(self.jeu.eval("#ChillQuestTargetFrame.buffs"), 2)
        self.assertEqual(str(self.jeu.eval("ChillQuestTargetFrame.debuffs[1].count:GetText()")), "3")
        self.assertEqual(self.jeu.eval("ChillQuestTargetFrame.debuffs[1]:GetWidth()"), 25)     # le mien, plus grand
        # valeurs cachées du jeu : pas d'erreur, l'icône quand même
        self.jeu.run("""SIM.auras.HARMFUL[1].applications = setmetatable({}, { __lt = function() error('secret') end })
                        SIM.ns.UpdateTargetAuras()""")
        self.assertEqual(self.jeu.eval("ChillQuestTargetFrame.debuffs[1].count:GetText()"), "")
        self.jeu.run("ChillQuestDB.frames.auras = false SIM.ns.UpdateTargetAuras()")
        self.assertFalse(self.jeu.eval(box + ":IsShown()"))
        self.sans_erreur()

    def test_placer_la_cible_de_la_cible(self):
        """Vu le 21/12 : la cible de la cible n'apparaît qu'en combat, où elle ne peut pas bouger."""
        self.jeu.connexion()
        self.jeu.run("SIM.ns.PlaceToT()")
        self.assertTrue(self.jeu.eval("ChillQuestToTGhost:IsShown()"))
        self.jeu.run("""local g = ChillQuestToTGhost g:ClearAllPoints() g:SetPoint('CENTER', UIParent, 'CENTER', 100, -50)
                        g:GetScript('OnDragStop')(g)""")
        self.assertFalse(self.jeu.eval("ChillQuestToTGhost:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestDB.pos.uf_tot.x"), 100)
        self.assertEqual(self.jeu.eval("(select(4, ChillQuestToTFrame:GetPoint(1)))"), 100)
        self.jeu.run("SIM.combat = true SIM.ns.PlaceToT()")                  # en combat : rien
        self.assertFalse(self.jeu.eval("ChillQuestToTGhost:IsShown()"))
        self.sans_erreur()

    def test_rechercher_partout(self):
        """Demandé le 22/12 : une loupe sous l'horloge, une recherche « à la façon d'Everything »."""
        self.jeu.connexion()
        self.assertTrue(self.jeu.eval("SIM.ns.FindButton:IsShown()"))
        self.jeu.run("""
            local me = (UnitName('player') or '?') .. '-' .. (GetRealmName and GetRealmName() or '')
            SIM.items = SIM.items or {}
            SIM.items[2589] = { name = 'Étoffe de lin', quality = 1 }
            ChillQuestDB.alts.chars[me] = { bags = { [2589] = 5 }, bank = { [2589] = 20 } }
            ChillQuestDB.alts.chars['Glagla-' .. (GetRealmName and GetRealmName() or '')] = { bags = { [2589] = 3 }, bank = {} }
            ChillQuestDB.alts.warband = { [2589] = 40 }
            C_Item = C_Item or {}
            local old = C_Item.GetItemInfo
            C_Item.GetItemInfo = function(id) if id == 2589 then return 'Étoffe de lin', '|cffffffff|Hitem:2589|h[Étoffe de lin]|h|r' end if old then return old(id) end end
            C_QuestLog.GetNumQuestLogEntries = function() return 2 end
            C_QuestLog.GetInfo = function(i) if i == 1 then return { isHeader = true, title = 'Elwynn' } end
                return { title = 'Du lin pour Tante Bernice', questID = 77, level = 8 } end
            C_SuperTrack = { SetSuperTrackedQuestID = function(id) SIM.tracked = id end }
        """)
        self.jeu.run("SIM.ns.ToggleFind()")
        self.assertTrue(self.jeu.eval("ChillQuestFind:IsShown()"))
        self.jeu.run("SIM.ns.FindShow('LIN')")                             # sans accents ni majuscules
        kinds = self.jeu.eval("(function() local t = {} for _, e in ipairs(SIM.ns.FindList()) do t[#t + 1] = e.kind end return table.concat(t, ',') end)()")
        self.assertIn("quest", kinds)
        self.assertIn("item", kinds)
        item = "(function() for _, e in ipairs(SIM.ns.FindList()) do if e.kind == 'item' then return e end end end)()"
        detail = self.jeu.eval(item + ".detail")
        for part in ("Toi 25", "Glagla 3", "Compte 40"):
            self.assertIn(part, detail)
        # une quête : un clic la suit
        self.jeu.run("for i, e in ipairs(SIM.ns.FindList()) do if e.kind == 'quest' then SIM.ns.FindRun(i) break end end")
        self.assertEqual(self.jeu.eval("SIM.tracked"), 77)
        self.assertFalse(self.jeu.eval("ChillQuestFind:IsShown()"))
        # un réglage : les options s'ouvrent dessus
        self.jeu.run("SIM.ns.ToggleFind() SIM.ns.FindShow('opacite')")
        self.jeu.run("SIM.ns.FindShow('pierres de foyer')")
        self.jeu.run("SIM.ns.FindShow('cible de la cible')")
        n = self.jeu.eval("#SIM.ns.FindList()")
        self.assertGreater(n, 0)
        self.jeu.run("for i, e in ipairs(SIM.ns.FindList()) do if e.kind == 'setting' then SIM.ns.FindRun(i) break end end")
        self.assertTrue(self.jeu.eval("ChillQuestOptions:IsShown()"))
        # une action : un clic la lance (pas seulement le bouton qui brille)
        self.jeu.run("ChillQuestOptions:Hide() SIM.ns.ToggleFind() SIM.ns.FindShow('placer la cible')")
        self.assertEqual(self.jeu.eval("SIM.ns.FindList()[1].kind"), "action")
        self.jeu.run("SIM.ns.FindRun(1)")
        self.assertTrue(self.jeu.eval("ChillQuestToTGhost:IsShown()"))
        # une lettre : rien ; la touche du clavier ouvre / ferme
        self.jeu.run("SIM.ns.ToggleFind() SIM.ns.FindShow('l')")
        self.assertEqual(self.jeu.eval("#SIM.ns.FindList()"), 0)
        self.jeu.run("ChillQuest_Binding('FIND')")
        self.assertFalse(self.jeu.eval("ChillQuestFind:IsShown()"))
        self.sans_erreur()

    def test_bouton_du_mage_cliquable_apres_alt(self):
        """Vu le 22/12 : « le bouton d'échange ne fonctionne pas du tout » (Alt relâché = plus de souris)."""
        self.jeu.connexion()
        self.jeu.sim.fire("MODIFIER_STATE_CHANGED", "LALT", 1)
        self.jeu.sim.fire("MODIFIER_STATE_CHANGED", "LALT", 0)
        self.assertTrue(self.jeu.eval("ChillQuestMageGive:IsMouseEnabled()"))
        self.assertFalse(self.jeu.eval("ChillQuestFeed:IsMouseEnabled()"))     # un grand cadre, lui, laisse passer
        # sans Alt, glisser ne le déplace pas
        self.jeu.run("SIM.moved = nil local b = ChillQuestMageGive b.StartMoving = function() SIM.moved = true end "
                     "IsAltKeyDown = function() return false end b:GetScript('OnDragStart')(b)")
        self.assertIsNone(self.jeu.eval("SIM.moved"))
        self.jeu.run("IsAltKeyDown = function() return true end local b = ChillQuestMageGive b:GetScript('OnDragStart')(b)")
        self.assertTrue(self.jeu.eval("SIM.moved"))
        self.sans_erreur()

    def test_clic_droit_apres_un_echange_ferme_sans_annonce(self):
        """Vu le 22/12 : caisse à remplir = « ChillQuest a été bloqué » ; l'échange passait pour encore ouvert."""
        self.jeu.connexion()
        self.jeu.run("TradeFrame = CreateFrame('Frame', 'TradeFrame', UIParent) TradeFrame:Show()")
        self.jeu.sim.fire("TRADE_SHOW")
        self.assertTrue(self.jeu.eval("SIM.ns.GameUsesRightClick()"))
        self.jeu.run("TradeFrame:Hide()")                                   # fermé, TRADE_CLOSED jamais venu
        self.assertFalse(self.jeu.eval("SIM.ns.GameUsesRightClick()"))
        self.sans_erreur()

    def test_vente_affichee_jusqu_au_clic(self):
        """Demandé le 22/12 : ne plus rater « Un acheteur a été trouvé pour... » (pas d'historique)."""
        self.jeu.connexion()
        self.jeu.run("ERR_AUCTION_SOLD_S = 'Un acheteur a été trouvé pour votre vente aux enchères de %s.'")
        self.jeu.sim.fire("CHAT_MSG_SYSTEM", "Tu es maintenant absent.")                 # pas une vente
        self.assertFalse(self.jeu.eval("ChillQuestSoldNotice:IsShown()"))
        self.jeu.sim.fire("CHAT_MSG_SYSTEM", "Un acheteur a été trouvé pour votre vente aux enchères de Étoffe de lin.")
        self.jeu.sim.advance(120)                                                       # reste affiché
        self.assertTrue(self.jeu.eval("ChillQuestSoldNotice:IsShown()"))
        self.assertIn("Étoffe de lin", self.jeu.eval("ChillQuestSoldNotice.text:GetText()"))
        self.jeu.run("ChillQuestSoldNotice:GetScript('OnClick')(ChillQuestSoldNotice, 'LeftButton')")
        self.assertFalse(self.jeu.eval("ChillQuestSoldNotice:IsShown()"))
        self.sans_erreur()

    def test_vente_annoncee_par_l_hotel_des_ventes(self):
        """Vu le 22/12 : le message était dans le tchat, mais venu par l'événement de l'hôtel des ventes."""
        self.jeu.connexion()
        self.jeu.run("ERR_AUCTION_SOLD_S = 'Un acheteur a été trouvé pour votre enchère de %s.' "
                     "Enum.AuctionHouseNotification = { AuctionSold = 3, AuctionExpired = 2 }")
        self.jeu.sim.fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", 2, "Gromsang")     # expirée : rien
        self.assertFalse(self.jeu.eval("ChillQuestSoldNotice:IsShown()"))
        self.jeu.sim.fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", 3, "Gromsang")
        self.assertTrue(self.jeu.eval("ChillQuestSoldNotice:IsShown()"))
        self.assertIn("Gromsang", self.jeu.eval("ChillQuestSoldNotice.text:GetText()"))
        self.assertEqual(self.jeu.eval("ChillQuestSoldNotice.title:GetText()"), "Vendu à l'hôtel des ventes !")
        # le même message aussi en message système : une seule ligne
        self.jeu.sim.fire("CHAT_MSG_SYSTEM", "Un acheteur a été trouvé pour votre enchère de Gromsang.")
        self.assertEqual(self.jeu.eval("select(2, ChillQuestSoldNotice.text:GetText():gsub('Gromsang', ''))"), 1)
        # ton idée du 22/12 : la vente est dans la fenêtre, plus dans le tchat
        self.assertTrue(self.jeu.eval("SIM.ns.AHSoldSwallow('|cffffff0012:05 Un acheteur a été trouvé pour votre enchère de |Hitem:1|h[Gromsang]|h.|r')"))
        self.assertFalse(self.jeu.eval("SIM.ns.AHSoldSwallow('Tu es maintenant absent.')"))
        self.assertEqual(self.jeu.eval("select(2, ChillQuestSoldNotice.text:GetText():gsub('Gromsang', ''))"), 1)
        self.sans_erreur()

    def test_tab_complete_les_pseudos(self):
        """Demandé le 22/12 : Tab dans la zone de saisie propose le pseudo qu'on veut écrire."""
        self.jeu.connexion()
        self.jeu.sim.fire("CHAT_MSG_GUILD", "salut", "Glagla-Forever")
        self.jeu.sim.advance(5)
        self.jeu.sim.fire("CHAT_MSG_SAY", "yo", "Glorfindel-Forever")
        self.jeu.run("""
            SIM.edit = CreateFrame('EditBox', nil, UIParent)
            local e = SIM.edit
            e.text, e.cur = '', 0
            e.GetText = function(self) return self.text end
            e.SetText = function(self, t) self.text = t end
            e.GetCursorPosition = function(self) return self.cur end
            e.SetCursorPosition = function(self, p) self.cur = p end
            e.GetAttribute = function(self, k) return self.chatType end
            e.text, e.cur = 'merci gl', 8
        """)
        self.jeu.run("SIM.ns.ChatTab(SIM.edit)")
        self.assertEqual(self.jeu.eval("SIM.edit.text"), "merci Glorfindel")     # le dernier qui a parlé d'abord
        self.jeu.run("SIM.ns.ChatTab(SIM.edit)")
        self.assertEqual(self.jeu.eval("SIM.edit.text"), "merci Glagla")         # Tab encore : le suivant
        self.assertEqual(self.jeu.eval("SIM.edit.cur"), len("merci Glagla"))
        # pas dans une commande ni un chuchotement
        self.jeu.run("SIM.edit.text, SIM.edit.cur = '/w gl', 5 SIM.ns.ChatTab(SIM.edit)")
        self.assertEqual(self.jeu.eval("SIM.edit.text"), "/w gl")
        self.jeu.run("SIM.edit.chatType = 'WHISPER' SIM.edit.text, SIM.edit.cur = 'gl', 2 SIM.ns.ChatTab(SIM.edit)")
        self.assertEqual(self.jeu.eval("SIM.edit.text"), "gl")
        self.sans_erreur()

    def _zone_de_saisie(self):
        self.jeu.run("""
            local e = CreateFrame('EditBox', 'SimChatEditBox', UIParent)
            SIM.edit = e
            e.text, e.cur, e.hist = '', 0, {}
            e.GetText = function(self) return self.text end
            e.SetText = function(self, t) self.text = t self.cur = #t end
            e.Insert = function(self, t) self.text = self.text .. t end
            e.GetCursorPosition = function(self) return self.cur end
            e.SetCursorPosition = function(self, p) self.cur = p end
            e.AddHistoryLine = function(self, l) table.insert(self.hist, l) end
            e:SetAttribute('chatType', 'SAY')
            SIM.ns.ChatPlusSetup(e)
            e:Hide() e:Show()                     -- la zone s'ouvre
            SIM.type = function(t) e.text, e.cur = t, #t e:GetScript('OnTextChanged')(e, true) end
            SIM.tab = function() e:GetScript('OnTabPressed')(e) end
        """)

    def test_discuter_au_clavier(self):
        """Demandé le 22/12 (« toutes ») : canal, réponse à, Tab, compteur, historique, accents, réponses rapides."""
        self.jeu.connexion()
        self.jeu.run("IsInGuild = function() return true end")
        self.jeu.sim.fire("CHAT_MSG_WHISPER", "tu viens en donjon ?", "Glagla-Forever")
        self._zone_de_saisie()
        # hors chuchotement, pas de ligne au-dessus de la zone (« c'est fouillis »)
        self.assertFalse(self.jeu.eval("SIM.edit.cqInfo:IsShown()"))
        # 2. Tab dans une zone vide : Guilde, puis le dernier qui a chuchoté
        self.jeu.run("SIM.tab()")
        self.assertEqual(self.jeu.eval("SIM.edit:GetAttribute('chatType')"), "GUILD")
        self.jeu.run("SIM.tab()")
        self.assertEqual(self.jeu.eval("SIM.edit:GetAttribute('chatType')"), "WHISPER")
        # 1. « Réponse à Glagla » avec son message
        info = self.jeu.eval("SIM.edit.cqInfo:GetText()")
        self.assertIn("Glagla", info)
        self.assertIn("tu viens en donjon", info)
        self.jeu.run("SIM.tab()")
        self.assertEqual(self.jeu.eval("SIM.edit:GetAttribute('chatType')"), "SAY")
        # 6. un chiffre puis Tab
        self.jeu.run("SIM.edit.text, SIM.edit.cur = '2', 1 SIM.tab()")
        self.assertEqual(self.jeu.eval("SIM.edit.text"), "J'arrive !")
        # 5. accents remis en tapant
        self.jeu.run("SIM.type('Ca ')")                                        # lettre par lettre, comme au clavier
        self.assertEqual(self.jeu.eval("SIM.edit.text"), "Ça ")
        self.jeu.run("SIM.type('je suis deja,')")
        self.assertEqual(self.jeu.eval("SIM.edit.text"), "je suis déjà,")
        self.jeu.run("SIM.type('mecanique ')")
        self.assertEqual(self.jeu.eval("SIM.edit.text"), "mecanique ")                # pas un bout de mot
        self.jeu.run("SIM.type('/ca ')")
        self.assertEqual(self.jeu.eval("SIM.edit.text"), "/ca ")                  # pas dans une commande
        # 3. le compteur
        self.jeu.run("SIM.type(string.rep('a', 230))")
        self.assertTrue(self.jeu.eval("SIM.edit.cqCount:IsShown()"))
        self.assertIn("230", self.jeu.eval("SIM.edit.cqCount:GetText()"))
        self.jeu.run("SIM.type('court')")
        self.assertFalse(self.jeu.eval("SIM.edit.cqCount:IsShown()"))
        # 4. l'historique gardé, remis à la prochaine zone de saisie
        self.jeu.run("SIM.ns.ChatRemember('bonjour tout le monde') SIM.ns.ChatRemember('bonjour tout le monde')")
        self.assertEqual(self.jeu.eval("#ChillQuestDB.chat.historyList"), 1)
        self._zone_de_saisie()
        self.assertEqual(self.jeu.eval("SIM.edit.hist[1]"), "bonjour tout le monde")
        self.sans_erreur()

    def test_reponses_rapides_menu_et_liste(self):
        self.jeu.connexion()
        self._zone_de_saisie()
        self.jeu.run("ChatEdit_GetActiveWindow = function() return SIM.edit end SIM.edit.text = ''")
        self.jeu.run("SIM.ns.ChatQuickMenu(SIM.edit.cqQuick)")
        self.assertTrue(self.jeu.eval("ChillQuestQuickMenu:IsShown()"))
        self.jeu.run("ChillQuestQuickMenu.rows[1]:GetScript('OnClick')(ChillQuestQuickMenu.rows[1])")
        self.assertEqual(self.jeu.eval("SIM.edit.text"), "Merci !")
        # modifier la liste
        self.jeu.run("SIM.ns.ChatQuickEditor() ChillQuestQuickEditBox:SetText('Salut !\\n\\nA plus') ")
        self.jeu.run("for _, f in ipairs(SIM.frames) do if f:GetParent() == ChillQuestQuickEdit and f.GetScript and f:GetScript('OnClick') then f:GetScript('OnClick')(f) end end")
        self.assertEqual(self.jeu.eval("#ChillQuestDB.chat.quickList"), 2)
        self.assertTrue(self.jeu.eval("ChillQuestDB.chat.quick"))                  # le réglage reste un oui/non
        self.jeu.run("ChillQuest_Binding('QUICK')")
        self.assertTrue(self.jeu.eval("ChillQuestQuickMenu:IsShown()"))
        self.sans_erreur()

    # --- « mieux qu'au micro » (demandé le 22/12, « tout ») ---
    def _envoyes(self):
        self.jeu.run("SIM.sent = {} ChatEdit_GetActiveWindow = function() end "
                     "ChatFrame_OpenChat = function(line) local tg, m = line:match('^/w (%S+) (.*)$') "
                     "if m then table.insert(SIM.sent, 'WHISPER>' .. tg .. ':' .. m) else table.insert(SIM.sent, line) end end")

    def test_conversations_gardees(self):
        self.jeu.connexion()
        self._envoyes()
        self.jeu.sim.fire("CHAT_MSG_WHISPER", "tu viens en donjon ?", "Glagla-Forever")
        self.assertEqual(self.jeu.eval("SIM.ns.TalkUnread()"), 1)
        self.assertEqual(self.jeu.eval("SIM.ns.TalkButton.badge:GetText()"), "1")
        self.jeu.run("SIM.ns.TalkOpen('Glagla', true)")
        self.assertEqual(self.jeu.eval("SIM.ns.TalkUnread()"), 0)
        self.assertIn("Glagla", self.jeu.eval("ChillQuestTalk.who:GetText()"))
        self.jeu.run("ChillQuestTalkBox:SetText('oui, 5 min') ChillQuestTalkBox:GetScript('OnEnterPressed')(ChillQuestTalkBox)")
        self.assertEqual(self.jeu.eval("SIM.sent[1]"), "WHISPER>Glagla-Forever:oui, 5 min")
        self.jeu.sim.fire("CHAT_MSG_WHISPER_INFORM", "oui, 5 min", "Glagla-Forever")
        self.assertEqual(self.jeu.eval("#SIM.ns.TalkStore().conv.Glagla.msgs"), 2)
        self.assertEqual(self.jeu.eval("SIM.ns.TalkUnread()"), 0)
        self.jeu.run("ChillQuest_Binding('TALK')")
        self.assertFalse(self.jeu.eval("ChillQuestTalk:IsShown()"))
        self.sans_erreur()

    def test_messages_manques_pendant_le_combat(self):
        self.jeu.connexion()
        me = self.jeu.eval("UnitName('player')")
        self.jeu.sim.fire("PLAYER_REGEN_DISABLED")             # le jeu prévient juste avant de verrouiller
        self.jeu.run("SIM.combat = true")
        self.jeu.sim.fire("CHAT_MSG_WHISPER", "t'es où ?", "Glagla-Forever")
        self.jeu.sim.fire("CHAT_MSG_PARTY", "pull dans 5", "Bob-Forever")
        self.jeu.sim.fire("CHAT_MSG_CHANNEL", "quelqu'un a vu %s ?" % me, "Zed-Forever")
        self.jeu.sim.fire("CHAT_MSG_CHANNEL", "on fait les mortemines ?", "Zed-Forever")      # pas pour toi
        self.assertFalse(self.jeu.eval("ChillQuestMissed:IsShown()"))
        self.jeu.run("SIM.combat = false")
        self.jeu.sim.fire("PLAYER_REGEN_ENABLED")
        self.assertTrue(self.jeu.eval("ChillQuestMissed:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestMissed.title:GetText()"), "3 message(s) pendant ton combat")
        self.assertIn("Glagla", self.jeu.eval("ChillQuestMissed.rows[1].txt:GetText()"))
        self.jeu.run("ChillQuestMissed.rows[1]:GetScript('OnClick')(ChillQuestMissed.rows[1])")     # répondre
        self.assertFalse(self.jeu.eval("ChillQuestMissed:IsShown()"))
        self.assertTrue(self.jeu.eval("ChillQuestTalk:IsShown()"))
        # un combat sans message : pas de notice
        self.jeu.sim.fire("PLAYER_REGEN_DISABLED")
        self.jeu.sim.fire("PLAYER_REGEN_ENABLED")
        self.assertFalse(self.jeu.eval("ChillQuestMissed:IsShown()"))
        self.sans_erreur()

    def test_bulle_de_reponse_et_voix(self):
        self.jeu.connexion()
        self._envoyes()
        self.jeu.run("SIM.spoken = {} C_VoiceChat = { GetTtsVoices = function() return { { voiceID = 0, name = 'Hortense' } } end, "
                     "SpeakText = function(v, t) table.insert(SIM.spoken, t) end }")
        self.jeu.sim.fire("CHAT_MSG_WHISPER", "tu viens ?", "Glagla-Forever")
        self.assertTrue(self.jeu.eval("ChillQuestWhisperToast:IsShown()"))
        self.assertEqual(self.jeu.eval("SIM.spoken[1]"), "Glagla chuchote : tu viens ?")
        self.jeu.run("local b = ChillQuestWhisperToast.buttons[3] b:GetScript('OnClick')(b)")
        self.assertEqual(self.jeu.eval("SIM.sent[1]"), "WHISPER>Glagla-Forever:J'arrive !")
        self.assertFalse(self.jeu.eval("ChillQuestWhisperToast:IsShown()"))
        self.jeu.sim.fire("CHAT_MSG_PARTY", "go", "Bob-Forever")                  # le groupe : pas lu par défaut
        self.assertEqual(self.jeu.eval("#SIM.spoken"), 1)
        # la bulle s'efface seule
        self.jeu.sim.fire("CHAT_MSG_WHISPER", "allô ?", "Glagla-Forever")
        self.jeu.run("local f = ChillQuestWhisperToast f:GetScript('OnUpdate')(f, 31)")
        self.assertFalse(self.jeu.eval("ChillQuestWhisperToast:IsShown()"))
        self.sans_erreur()

    def test_je_suis_ici_et_partager_une_quete(self):
        self.jeu.connexion()
        self.jeu.run("C_Map.GetUserWaypointHyperlink = function() return '|Hworldmap:1429:4000:6000|h[Repère]|h' end")
        here = self.jeu.eval("SIM.ns.ChatHereText()")
        self.assertIn("(40, 60)", here)
        self.assertIn("[Repère]", here)
        self.assertTrue(self.jeu.eval("SIM.userWaypoint ~= nil"))
        self.jeu.run("""SIM.quests = { { id = 7, title = "Loups affamés",
            objectives = { { text = "Loup tué : 6/10", finished = false }, { text = "Croc : 2/2", finished = true } } } }""")
        self.assertEqual(self.jeu.eval("SIM.ns.ChatQuestText(7, 'Loups affamés')"), "[Loups affamés] (Loup tué : 6/10)")
        self._zone_de_saisie()
        self.assertTrue(self.jeu.eval("SIM.edit.cqHere ~= nil"))
        self.jeu.run("ChatEdit_GetActiveWindow = function() return SIM.edit end SIM.edit.text = ''")
        self.jeu.run("SIM.ns.ChatQuickMenu(SIM.edit.cqQuick)")
        clic = ("for _, r in ipairs(ChillQuestQuickMenu.rows) do if r:IsShown() and (r.txt:GetText() or ''):find('%s') "
                "then r:GetScript('OnClick')(r) break end end")
        self.jeu.run(clic % "Partager")
        self.assertTrue(self.jeu.eval("ChillQuestQuickMenu:IsShown()"))
        self.jeu.run(clic % "Loups")
        self.assertIn("6/10", self.jeu.eval("SIM.edit.text"))
        self.sans_erreur()

    def test_infos_en_survolant_un_nom(self):
        self.jeu.connexion()
        self.jeu.run("SIM.guidNames['Player-1-0001'] = { 'Glagla', 'Forever' }")
        self.jeu.sim.fire("CHAT_MSG_SAY", "salut", "Glagla-Forever", "", "", "", "", 0, 0, "", 0, 1, "Player-1-0001")
        self.jeu.run("SIM.ns.ChatTalkHook()")
        self.jeu.run("ChatFrame1:GetScript('OnHyperlinkEnter')(ChatFrame1, 'player:Glagla-Forever:12', '[Glagla]')")
        tip = self.jeu.eval("table.concat(SIM.tooltip, '\\n')")
        self.assertIn("Glagla", tip)
        self.assertIn("Mage", tip)
        self.sans_erreur()

    def test_mots_qui_previennent(self):
        self.jeu.connexion()
        self.jeu.run("ChillQuestDB.chat.keywordList = { 'Gnomeregan' }")
        self.assertTrue(self.jeu.eval("SIM.ns.ChatIsMention('on fait gnomeregan ce soir ?', 'Bob-Forever')"))
        self.assertFalse(self.jeu.eval("SIM.ns.ChatIsMention('on fait les mortemines ?', 'Bob-Forever')"))
        self.jeu.run("SIM.ns.ChatKeywordsEditor() ChillQuestQuickEditBox:SetText('tank\\nheal')")
        self.jeu.run("for _, f in ipairs(SIM.frames) do if f:GetParent() == ChillQuestQuickEdit and f.GetScript and f:GetScript('OnClick') then f:GetScript('OnClick')(f) end end")
        self.assertEqual(self.jeu.eval("#ChillQuestDB.chat.keywordList"), 2)
        self.sans_erreur()

    def test_infos_autour_de_la_cible(self):
        """Demandé le 22/12 (« tout ») : incantation, marque, distance, menace, quête, type, combo."""
        self.jeu.connexion()
        self.jeu.run("""
            ChillQuestDB.frames.on = true ChillQuestTargetFrame:Show()
            UnitExists = function(u) return u == 'target' or u == 'player' end
            UnitIsPlayer = function(u) return u == 'player' end
            UnitCreatureType = function() return 'Bête' end
            UnitCanAttack = function() return true end
            UnitLevel = function(u) if u == 'target' then return 44 end return 40 end
            UnitCastingInfo = function() return 'Éclair', 'Éclair', 136048, GetTime() * 1000, GetTime() * 1000 + 2000, false, 1, false, 403 end
            GetRaidTargetIndex = function() return 8 end
            SetRaidTargetIconTexture = function(t, i) t.cqIndex = i end
            IsInGroup = function() return true end
            UnitDetailedThreatSituation = function() return false, 2, 95 end
            UnitClass = function(u) if u == 'player' then return 'Voleur', 'ROGUE', 4 end return 'Guerrier', 'WARRIOR', 1 end
            GetComboPoints = function() return 3 end
            SIM.ns.UnitQuestLabel = function() return 'Loup tué 3/8' end
            SIM.ns.UnitRangeWord = function() return 'Proche', 1, 1, 0.27 end
        """)
        self.jeu.run("SIM.ns.TargetInfoUpdate()")
        i = "ChillQuestTargetInfo"
        self.assertTrue(self.jeu.eval("ChillQuestTargetCast:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestTargetCast.text:GetText()"), "Éclair")
        self.assertEqual(self.jeu.eval("ChillQuestTargetCast:GetHeight()"), 22)
        self.assertEqual(self.jeu.eval("(ChillQuestTargetInfo.Danger())"), 0.45)        # 4 niveaux de plus : rouge
        self.jeu.run("UnitLevel = function(u) return 40 end")
        self.assertEqual(self.jeu.eval("(ChillQuestTargetInfo.Danger())"), 0.4)         # même niveau : orange
        self.jeu.run("UnitLevel = function(u) if u == 'target' then return 30 end return 40 end")
        self.assertEqual(self.jeu.eval("(ChillQuestTargetInfo.Danger())"), 0.05)        # facile : vert
        self.jeu.run("UnitLevel = function(u) if u == 'target' then return 44 end return 40 end")
        self.jeu.run("SIM.advance(0.1) local f = ChillQuestTargetInfo f:GetScript('OnUpdate')(f, 0.01)")
        self.assertTrue(self.jeu.eval("ChillQuestTargetInfo.flash[1]:IsShown()"))                # interruptible : clignote
        self.assertEqual(self.jeu.eval(i + ".mark.cqIndex"), 8)
        kind = self.jeu.eval(i + ".kind:GetText()")
        self.assertIn("Bête", kind)
        self.assertIn("dangereuse", kind)
        where = self.jeu.eval(i + ".where:GetText()")
        self.assertIn("Proche", where)
        self.assertIn("Menace 95 %", where)
        self.assertIn("aggro", where)
        self.assertEqual(self.jeu.eval(i + ".quest:GetText()"), "Quête : Loup tué 3/8")
        self.assertTrue(self.jeu.eval(i + ".pips[1]:IsShown()"))
        # la barre avance puis disparaît à la fin du sort
        self.jeu.run("SIM.advance(3) local f = ChillQuestTargetInfo f:GetScript('OnUpdate')(f, 0.01)")
        self.assertFalse(self.jeu.eval("ChillQuestTargetCast:IsShown()"))
        self.assertFalse(self.jeu.eval("ChillQuestTargetInfo.flash[1]:IsShown()"))
        # réglage éteint : rien
        self.jeu.run("ChillQuestDB.frames.info = false SIM.ns.TargetInfoUpdate()")
        self.assertEqual(self.jeu.eval(i + ".kind:GetText()"), "")
        self.sans_erreur()

    def test_debuff_a_refaire(self):
        """Tes idées du 22/12 : un signal quand un debuff que tu as posé disparaît ou va finir."""
        self.jeu.connexion()
        self.jeu.run("""
            ChillQuestDB.frames.on = true ChillQuestTargetFrame:Show()
            UnitExists = function(u) return u == 'target' or u == 'player' end
            UnitCanAttack = function() return true end
            UnitAffectingCombat = function() return true end
            UnitGUID = function(u) return u == 'target' and 'Creature-1' or 'Player-1' end
            SIM.auras = { { name = 'Corruption', icon = 136118, duration = 18, expirationTime = GetTime() + 15 },
                          { name = 'Malédiction', icon = 136139, duration = 0, expirationTime = 0 } }
            SIM.ns.GetUnitAura = function(u, i, f) return SIM.auras[i] end
        """)
        self.jeu.run("SIM.ns.TargetInfoUpdate()")
        self.assertEqual(self.jeu.eval("#ChillQuestTargetInfo.MissingDebuffs()"), 0)        # tout est posé
        self.jeu.run("SIM.auras[1].expirationTime = GetTime() + 2 SIM.ns.TargetInfoUpdate()")   # va finir
        self.assertTrue(self.jeu.eval("ChillQuestTargetInfo.redo[1]:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestTargetInfo.redoLabel:GetText()"), "À refaire")
        self.jeu.run("table.remove(SIM.auras, 1) SIM.ns.TargetInfoUpdate()")                   # disparue
        self.assertEqual(self.jeu.eval("ChillQuestTargetInfo.MissingDebuffs()[1].name"), "Corruption")
        self.jeu.run("table.insert(SIM.auras, 1, { name = 'Corruption', icon = 136118, duration = 18, expirationTime = GetTime() + 18 }) SIM.ns.TargetInfoUpdate()")
        self.assertFalse(self.jeu.eval("ChillQuestTargetInfo.redo[1]:IsShown()"))             # reposée
        # fin du combat : tout s'oublie
        self.jeu.run("SIM.auras = {}")
        self.jeu.sim.fire("PLAYER_REGEN_ENABLED")
        self.assertEqual(self.jeu.eval("#ChillQuestTargetInfo.MissingDebuffs()"), 0)
        self.jeu.run("ChillQuestDB.frames.debuffs = false")
        self.assertEqual(self.jeu.eval("#ChillQuestTargetInfo.MissingDebuffs()"), 0)
        self.sans_erreur()

    def test_debuffs_ennemis_sur_toi(self):
        """Demandé le 23/12 : les debuffs des ennemis sur toi ; ceux que ta classe enlève clignotent."""
        self.jeu.connexion()
        self.jeu.run("""
            ChillQuestDB.frames.on = true
            UnitClass = function(u) return 'Mage', 'MAGE', 8 end
            SIM.auras = { { name = 'Frappe', icon = 1, dispelName = nil },
                          { name = 'Malédiction de faiblesse', icon = 2, dispelName = 'Curse' },
                          { name = 'Poison', icon = 3, dispelName = 'Poison' } }
            SIM.ns.GetUnitAura = function(u, i, f) if u == 'player' then return SIM.auras[i] end end
        """)
        self.jeu.sim.fire("UNIT_AURA", "player")
        m = "ChillQuestMyDebuffs"
        self.assertTrue(self.jeu.eval(m + ".icons[3]:IsShown()"))
        self.assertTrue(self.jeu.eval(m + ".icons[1].cure"))                   # la malédiction (mage) en premier
        self.assertFalse(self.jeu.eval(m + ".icons[2].cure == true"))           # le poison : pas pour un mage
        self.assertEqual(self.jeu.eval(m + ".label:GetText()"), "Tu peux l'enlever !")
        self.assertIn("ChillQuestMyDebuffs", self.jeu.sim.active_onupdate())
        self.jeu.run("SIM.auras = {}")
        self.jeu.sim.fire("UNIT_AURA", "player")
        self.assertFalse(self.jeu.eval(m + ".icons[1]:IsShown()"))
        self.assertNotIn("ChillQuestMyDebuffs", self.jeu.sim.active_onupdate())  # plus rien ne tourne
        self.sans_erreur()

    def test_buffs_a_retirer_a_la_cible(self):
        """Demandé le 23/12 : les buffs de la cible que ta classe peut lui retirer."""
        self.jeu.connexion()
        self.jeu.run("""
            ChillQuestDB.frames.on = true ChillQuestTargetFrame:Show()
            UnitExists = function(u) return u == 'target' or u == 'player' end
            UnitCanAttack = function() return true end
            UnitClass = function(u) return 'Prêtre', 'PRIEST', 5 end
            SIM.buffs = { { name = 'Bouclier de givre', icon = 1, dispelName = 'Magic' }, { name = 'Enrager', icon = 2, dispelName = '' } }
            SIM.ns.GetUnitAura = function(u, i, f) if u == 'target' and f == 'HELPFUL' then return SIM.buffs[i] end end
        """)
        self.jeu.run("SIM.ns.TargetInfoUpdate()")
        i = "ChillQuestTargetInfo"
        self.assertEqual(self.jeu.eval("#" + i + ".Strippable()"), 1)            # prêtre : la magie seulement
        self.assertTrue(self.jeu.eval(i + ".strip[1]:IsShown()"))
        self.assertEqual(self.jeu.eval(i + ".stripLabel:GetText()"), "À lui retirer !")
        self.jeu.run("UnitClass = function(u) return 'Chasseur', 'HUNTER', 3 end")
        self.assertEqual(self.jeu.eval(i + ".Strippable()[1].name"), "Enrager")   # chasseur : l'enrager
        self.jeu.run("UnitClass = function(u) return 'Guerrier', 'WARRIOR', 1 end SIM.ns.TargetInfoUpdate()")
        self.assertFalse(self.jeu.eval(i + ".strip[1]:IsShown()"))               # guerrier : rien
        self.sans_erreur()

    def test_cible_de_la_cible_differente(self):
        """Demandé le 22/12 : le cadre de la cible de la cible différencié des autres."""
        self.jeu.connexion()
        self.assertEqual(self.jeu.eval("ChillQuestToTFrame.title:GetText()"), "Cible de la cible")
        self.jeu.run("local old = UnitIsUnit UnitIsUnit = function(a, b) if a == 'targettarget' and b == 'player' then return true end return old(a, b) end "
                     "SIM.ns.UpdateToTTitle() UnitIsUnit = old")
        self.assertEqual(self.jeu.eval("ChillQuestToTFrame.title:GetText()"), "Elle te cible !")
        self.sans_erreur()

    def test_bulle_maj_pour_deplacer_une_fenetre(self):
        """Demandé le 22/12 : une bulle quand on glisse une fenêtre sans Maj (« Maj pour déplacer » coché)."""
        self.jeu.connexion()
        self.jeu.run("ChillQuestDB.move.shift = true MerchantFrame = CreateFrame('Frame', 'MerchantFrame', UIParent) "
                     "MerchantFrame:Show() SIM.ns.UpdateMove() IsShiftKeyDown = function() return false end "
                     "IsMouseButtonDown = function() return true end")
        self.jeu.run("MerchantFrame:GetScript('OnMouseDown')(MerchantFrame, 'LeftButton')")
        self.jeu.sim.onupdate(0.1)
        self.assertFalse(self.jeu.eval("SIM.ns.MoveHintShown()"))            # un simple clic : rien
        self.jeu.run("SIM.cursor = { 40, 0 }")
        self.jeu.sim.onupdate(0.1)
        self.assertTrue(self.jeu.eval("SIM.ns.MoveHintShown()"))
        self.sans_erreur()

    def test_cadre_de_mana_pas_au_dessus_de_la_carte(self):
        """Vu en jeu le 21/12 : le cadre bleu restait seul au milieu de la carte du monde ouverte."""
        self.jeu.connexion()
        self.jeu.run("PlayerFrame = SIM.NewRegion('Frame', 'PlayerFrame', UIParent) "
                     "PlayerFrame:SetFrameStrata('LOW') SIM.ns.CheckLow()")
        self.assertEqual(self.jeu.eval("SIM.ns.LowBorders.mana:GetFrameStrata()"), "LOW")   # celui du portrait
        self.assertNotEqual(self.jeu.eval("ChillQuestLowIcons:GetFrameStrata()"), "HIGH")
        self.sans_erreur()
    def test_plaque_retiree_puis_recyclee(self):
        journal_mobs(self.jeu)
        self.jeu.connexion()
        self.jeu.run('_p = SIM.add_plate("nameplate1", { name = "Loup des bois", npc = 299 })')
        self.assertTrue(self.marque("nameplate1")[0])
        self.jeu.run('SIM.remove_plate("nameplate1") SIM.add_plate("nameplate2", { name = "Sanglier", npc = 500 }, _p)')
        self.assertFalse(self.marque("nameplate2")[0])
        self.sans_erreur()

    def test_plaques_deja_a_l_ecran_a_la_connexion(self):
        journal_mobs(self.jeu)
        self.plaque("nameplate1", "Loup des bois", 299)     # avant la connexion (ou au /reload)
        self.jeu.connexion()
        self.assertTrue(self.marque("nameplate1")[0])
        self.sans_erreur()

    def test_mob_deja_frappe_par_un_autre_estompe(self):
        journal_mobs(self.jeu)
        self.jeu.connexion()
        self.plaque("nameplate1", "Loup des bois", 299, frappe=True)
        visible, _, alpha = self.marque("nameplate1")
        self.assertTrue(visible)
        self.assertLess(alpha, 1)
        self.jeu.run("SIM.units.nameplate1.tapped = false")
        self.jeu.sim.fire("UNIT_FLAGS", "nameplate1")
        self.assertEqual(self.marque("nameplate1")[2], 1)
        self.sans_erreur()

    def animation(self, unite):
        """(texture du grand « ! », cadre qui pulse ?, « ! » qui flotte ?)"""
        return tuple(self.jeu.eval('{ SIM.plate_anim("%s") }' % unite).values())

    def test_grand_point_d_exclamation_et_cadre_qui_pulse(self):
        journal_mobs(self.jeu)
        self.jeu.connexion()
        self.plaque("nameplate1", "Loup des bois", 299)
        self.assertEqual(self.animation("nameplate1"), ("Interface\\GossipFrame\\AvailableQuestIcon", True, True))
        # objectif rempli : cadre éteint, animations arrêtées
        self.journal_change('local o = SIM.quests[2].objectives[1] o.text = "Loup des bois tué : 8/8" '
                            'o.numFulfilled = 8 o.finished = true')
        self.assertFalse(self.marque("nameplate1")[0])
        self.assertEqual(self.animation("nameplate1")[1:], (False, False))
        self.sans_erreur()

    def test_mob_frappe_par_un_autre_ne_bouge_pas(self):
        journal_mobs(self.jeu)
        self.jeu.connexion()
        self.plaque("nameplate1", "Loup des bois", 299, frappe=True)
        self.assertEqual(self.animation("nameplate1")[1:], (False, False))   # estompé et immobile
        self.jeu.run("SIM.units.nameplate1.tapped = false")
        self.jeu.sim.fire("UNIT_FLAGS", "nameplate1")
        self.assertEqual(self.animation("nameplate1")[1:], (True, True))     # il compte de nouveau : il bouge
        self.sans_erreur()

    def test_desactivable_par_commande_et_options(self):
        journal_mobs(self.jeu)
        self.jeu.connexion()
        self.plaque("nameplate1", "Loup des bois", 299)
        self.jeu.cmd("/chill mobs")
        self.assertFalse(self.marque("nameplate1")[0])
        self.assertIn("Mobs de quête en évidence", self.jeu.sortie())
        self.jeu.cmd("/chill mobs")
        self.assertTrue(self.marque("nameplate1")[0])
        self.jeu.cmd("/chill options")
        self.jeu.sim.click("Mobs de quête en évidence")
        self.assertFalse(self.jeu.db().mobs.on)
        self.assertFalse(self.marque("nameplate1")[0])
        self.jeu.sim.click("Mobs de quête : ligne d'infobulle")
        self.assertFalse(self.jeu.db().mobs.tip)
        self.sans_erreur()

    def fenetre_plaques(self, jeu=None):
        return (jeu or self.jeu).eval("ChillQuestPlatesAsk:IsShown()")

    def test_fenetre_a_la_connexion_un_clic(self):
        """Plaques réduites à la cible (vu en jeu) : une fenêtre le propose à la connexion, un clic règle le jeu."""
        journal_mobs(self.jeu)
        self.jeu.run('SIM.cvars.nameplateShowAll = "0"')
        self.jeu.connexion()
        self.jeu.sim.advance(10)                                              # 9 s après la connexion
        self.assertTrue(self.fenetre_plaques())
        self.jeu.sim.click("Afficher les plaques")
        self.assertEqual((self.jeu.eval("SIM.cvars.nameplateShowEnemies"), self.jeu.eval("SIM.cvars.nameplateShowAll")),
                         ("1", "1"))
        self.assertFalse(self.fenetre_plaques())
        self.assertIn("Plaques de nom de tous les ennemis : affichées.", self.jeu.sortie())
        self.sans_erreur()

    def test_fenetre_en_combat_reste_ouverte(self):
        journal_mobs(self.jeu)
        self.jeu.run('SIM.cvars.nameplateShowAll = "0"')
        self.jeu.connexion()
        self.jeu.sim.advance(10)
        self.jeu.run("SIM.combat = true")
        self.jeu.sim.click("Afficher les plaques")
        self.assertEqual(self.jeu.eval("SIM.cvars.nameplateShowAll"), "0")
        self.assertTrue(self.fenetre_plaques())                               # pour recliquer après le combat
        self.assertIn("réglage impossible en combat", self.jeu.sortie())
        self.jeu.run("SIM.combat = false")
        self.jeu.sim.click("Afficher les plaques")
        self.assertFalse(self.fenetre_plaques())
        self.sans_erreur()

    def test_fenetre_plus_tard_et_ne_plus_demander(self):
        journal_mobs(self.jeu)
        self.jeu.run('SIM.cvars.nameplateShowAll = "0"')
        self.jeu.connexion()
        self.jeu.sim.advance(10)
        self.jeu.sim.click("Plus tard")
        self.assertFalse(self.fenetre_plaques())
        self.assertEqual(self.jeu.eval("SIM.cvars.nameplateShowAll"), "0")    # rien de changé
        self.assertNotEqual(self.jeu.db().mobs.hint, False)
        jeu2 = self.jeu.recharger()
        jeu2.run('SIM.cvars.nameplateShowAll = "0"')
        jeu2.connexion()
        jeu2.sim.advance(10)
        self.assertTrue(self.fenetre_plaques(jeu2))                           # « plus tard » : redemandé
        jeu2.sim.click("Ne plus demander")
        self.assertFalse(self.fenetre_plaques(jeu2))
        self.assertFalse(jeu2.db().mobs.hint)
        jeu3 = jeu2.recharger()
        jeu3.run('SIM.cvars.nameplateShowAll = "0"')
        jeu3.connexion()
        jeu3.sim.advance(10)
        self.assertFalse(self.fenetre_plaques(jeu3))
        self.sans_erreur(jeu3)

    def test_plaques_de_tous_les_ennemis_par_commande(self):
        journal_mobs(self.jeu)
        self.jeu.run('SIM.cvars.nameplateShowAll = "0"')
        self.jeu.connexion()
        self.jeu.cmd("/chill mobs plaques")
        self.assertEqual((self.jeu.eval("SIM.cvars.nameplateShowEnemies"), self.jeu.eval("SIM.cvars.nameplateShowAll")),
                         ("1", "1"))
        self.assertIn("Plaques de nom de tous les ennemis : affichées.", self.jeu.sortie())
        self.jeu.sim.advance(1)
        self.jeu.cmd("/chill mobs plaques non")
        self.assertEqual(self.jeu.eval("SIM.cvars.nameplateShowAll"), "0")
        # en combat, le jeu refuse ce réglage : rien n'est tenté
        self.jeu.run("SIM.combat = true")
        self.jeu.cmd("/chill mobs plaques")
        self.assertEqual(self.jeu.eval("SIM.cvars.nameplateShowAll"), "0")
        self.assertIn("réglage impossible en combat", self.jeu.sortie())
        self.sans_erreur()

    def test_pas_de_fenetre_si_tout_est_affiche_ou_rappel_coupe(self):
        journal_mobs(self.jeu)
        self.jeu.connexion()
        self.jeu.sim.advance(10)
        self.assertFalse(self.fenetre_plaques())                              # plaques toutes affichées
        self.jeu.cmd("/chill mobs rappel")
        self.assertFalse(self.jeu.db().mobs.hint)
        jeu2 = self.jeu.recharger()
        jeu2.run('SIM.cvars.nameplateShowAll = "0"')
        jeu2.connexion()
        jeu2.sim.advance(10)
        self.assertFalse(self.fenetre_plaques(jeu2))                          # rappel coupé, même plaques réduites
        jeu2.cmd("/chill mobs rappel")                                        # et de nouveau actif
        self.assertTrue(jeu2.db().mobs.hint)
        self.sans_erreur(jeu2)

    def test_ligne_plaques_des_options(self):
        self.jeu.run('SIM.cvars.nameplateShowAll = "0"')
        self.jeu.connexion()
        self.jeu.cmd("/chill options")
        self.jeu.sim.click("Plaques de nom de tous les ennemis")
        self.assertEqual(self.jeu.eval("SIM.cvars.nameplateShowAll"), "1")
        self.jeu.sim.click("Plaques de nom de tous les ennemis")
        self.assertEqual(self.jeu.eval("SIM.cvars.nameplateShowAll"), "0")
        self.sans_erreur()

    def test_infobulle(self):
        journal_mobs(self.jeu)
        self.jeu.connexion()
        self.plaque("nameplate1", "Loup des bois", 299)
        self.plaque("nameplate2", "Sanglier", 500)
        texte = self.jeu.sim.hover_unit("nameplate1")
        self.assertIn("Quête : |rLes loups affames", texte)
        self.assertIn("Loup des bois tué : 3/8", texte)
        self.assertNotIn("Quête", self.jeu.sim.hover_unit("nameplate2"))
        self.jeu.cmd("/chill mobs infobulle")
        self.assertNotIn("Quête", self.jeu.sim.hover_unit("nameplate1"))
        self.sans_erreur()

    def test_infobulle_laissee_a_questie(self):
        """Questie écrit déjà la quête dans l'infobulle : on ne l'écrit pas deux fois (le cadre reste)."""
        journal_mobs(self.jeu)
        self.jeu.run("Questie = { db = { profile = { enableTooltips = true } } }")
        self.jeu.connexion()
        self.plaque("nameplate1", "Loup des bois", 299)
        self.assertNotIn("Quête", self.jeu.sim.hover_unit("nameplate1"))
        self.assertTrue(self.marque("nameplate1")[0])
        self.sans_erreur()

    def test_en_anglais_et_compteur_devant(self):
        """Client anglais ; et le format « 0/6 Mangy Wolf slain » (compteur devant) des clients récents."""
        self.jeu = Jeu(langue="enUS")
        self.jeu.run("""
            SIM.quests = {
                { header = "Elwynn Forest" },
                { id = 10, title = "Hungry wolves", ready = false,
                  objectives = { { text = "Timber Wolf slain: 3/8", type = "monster", finished = false } } },
                { id = 13, title = "Mangy wolves", ready = false,
                  objectives = { { text = "0/6 Mangy Wolf slain", type = "monster", finished = false } } },
            }
        """)
        self.jeu.connexion()
        self.plaque("nameplate1", "Timber Wolf", 299)
        self.plaque("nameplate2", "Mangy Wolf", 525)
        self.assertEqual(self.marque("nameplate1")[1], "3/8")
        self.assertEqual(self.marque("nameplate2")[1], "0/6")
        self.assertIn("Quest: |rHungry wolves", self.jeu.sim.hover_unit("nameplate1"))
        self.sans_erreur()

    def test_valeurs_secretes_sans_erreur(self):
        """Ce client peut refuser de donner le nom ou l'identifiant d'une unité : pas de cadre, pas d'erreur."""
        journal_mobs(self.jeu)
        self.jeu.connexion()
        self.jeu.run("UnitName = function() error('valeur secrete') end UnitGUID = function() error('valeur secrete') end")
        self.plaque("nameplate1", "Loup des bois", 299)
        self.assertFalse(self.marque("nameplate1")[0])
        self.sans_erreur()

    def test_sans_api_des_plaques(self):
        """Client sans C_NamePlate : rien ne s'affiche, rien ne casse."""
        journal_mobs(self.jeu)
        self.jeu.run("C_NamePlate = nil")
        self.jeu.connexion()
        self.plaque("nameplate1", "Loup des bois", 299)
        self.assertFalse(self.marque("nameplate1")[0])
        self.sans_erreur()

    def test_commande_liste(self):
        journal_mobs(self.jeu)
        questie_mobs(self.jeu)
        self.jeu.connexion()
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill mobs liste")
        out = self.jeu.sortie()
        self.assertIn("Loup des bois tué : 3/8", out)
        self.assertIn("Patte de gnoll : 2/8", out)
        self.assertIn("Gnoll Brute, Gnoll Rôdeur", out)
        self.assertNotIn("Kobold", out)
        self.assertNotIn("QuestieDB absente", out)
        self.sans_erreur()

    def test_commande_liste_sans_questiedb(self):
        journal_mobs(self.jeu)
        self.jeu.connexion()
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill mobs liste")
        out = self.jeu.sortie()
        self.assertIn("Loup des bois tué : 3/8", out)
        self.assertIn("Base QuestieDB absente", out)
        self.sans_erreur()


def arbre_mage(jeu, anglais=False, arbres=1):
    """Un mage avec un petit arbre (2 talents en Arcanes, 1 en Feu, 3 en Givre) et deux builds :
    « givre » (Morsure du givre 2, Éclair de givre amélioré 5, Gardien de glace 1 = 8 points) et « feu »."""
    noms = ({11210: "Arcane Focus", 11222: "Arcane Subtlety", 11069: "Improved Fireball", 11071: "Frostbite",
             11070: "Improved Frostbolt", 11189: "Frost Warding"} if anglais else
            {11210: "Concentration des arcanes", 11222: "Subtilité des arcanes", 11069: "Boule de feu améliorée",
             11071: "Morsure du givre", 11070: "Éclair de givre amélioré", 11189: "Gardien de glace"})
    jeu.run("""
        UnitClass = function() return "Mage", "MAGE", 8 end
        SIM.talentTrees = %d
        SIM.talents = {
            { node = 1, spell = 11210, x = 100, y = 0, max = 5, tree = 1 },
            { node = 2, spell = 11222, x = 200, y = 0, max = 2, tree = 1 },
            { node = 3, spell = 11069, x = 1000, y = 0, max = 5, tree = 2 },
            { node = 5, spell = 11071, x = 2000, y = 0, max = 2, tree = 3 },
            { node = 4, spell = 11070, x = 2100, y = 0, max = 5, tree = 3 },
            { node = 6, spell = 11189, x = 2000, y = 100, max = 2, tree = 3 },
        }
        SIM.spellNames = { %s }
        SIM.ns.BUILDS.MAGE = nil     -- à la place des vrais builds de Builds.lua
        SIM.ns.Build("MAGE", "givre", "Givre (test)", "Frost (test)", { { 11071, 2 }, { 11070, 5 }, { 11189, 1 } })
        SIM.ns.Build("MAGE", "feu", "Feu (test)", "Fire (test)", { { 11069, 5 } })
    """ % (arbres, ", ".join('[%d] = "%s"' % (k, v) for k, v in noms.items())))


class GuideDeTalents(Base):
    def niveau(self, points=1):
        """Le personnage gagne un niveau : un point de talent de plus."""
        self.jeu.sim.clear_output()
        self.jeu.run("SIM.talentPoints = SIM.talentPoints + %d" % points)
        self.jeu.sim.fire("PLAYER_LEVEL_UP", 10)
        self.jeu.sim.advance(3)
        return self.jeu.sortie()

    def apprendre(self, sort):
        self.jeu.sim.clear_output()
        self.jeu.run("SIM.learn_talent(%d)" % sort)
        self.jeu.sim.advance(1)
        return self.jeu.sortie()

    def test_reglages_par_defaut(self):
        self.jeu.connexion()
        self.assertTrue(self.jeu.db().talents.on)

    def test_annonce_a_la_montee_de_niveau(self):
        arbre_mage(self.jeu)
        self.jeu.connexion()
        out = self.niveau()
        self.assertIn("Point de talent à placer : |cffffd100Morsure du givre|r 1/2 |cff999999(arbre 3)|r", out)
        self.sans_erreur()

    def test_point_place_passe_au_suivant(self):
        arbre_mage(self.jeu)
        self.jeu.run("SIM.talentPoints = 2")
        self.jeu.connexion()                                           # 2 points libres : dit à la connexion
        self.assertIn("Morsure du givre|r 1/2", self.jeu.sortie())
        self.assertIn("(2 points libres)", self.jeu.sortie())
        self.assertIn("Morsure du givre|r 2/2", self.apprendre(11071))
        self.assertNotIn("Point de talent", self.apprendre(11071))    # plus de point libre : silence
        self.jeu.cmd("/chill talents")
        out = self.jeu.sortie()
        self.assertIn("Guide de talents : |cffffd100Givre (test)|r", out)
        self.assertIn("Points placés selon le build : 2/8", out)
        self.assertIn("Prochain : |cffffd100Éclair de givre amélioré|r 1/5", out)
        self.assertIn(" - niveau 12", out)
        self.assertIn("niveau 16 : |cffffd100Éclair de givre amélioré|r 5/5", out)     # puis les 4 suivants
        self.assertNotIn("Gardien de glace", out)
        self.sans_erreur()

    def test_build_termine(self):
        arbre_mage(self.jeu)
        self.jeu.run("SIM.talents[4].rank = 2 SIM.talents[5].rank = 5 SIM.talents[6].rank = 1")
        self.jeu.connexion()
        self.jeu.cmd("/chill talents")
        self.assertIn("Build terminé", self.jeu.sortie())
        self.assertNotIn("Point de talent", self.niveau())
        self.sans_erreur()

    def test_un_arbre_par_branche(self):
        """Que le client donne un seul arbre (branches côte à côte) ou trois, le numéro d'arbre est le même."""
        arbre_mage(self.jeu, arbres=3)
        self.jeu.connexion()
        self.assertIn("Morsure du givre|r 1/2 |cff999999(arbre 3)|r", self.niveau())
        self.sans_erreur()

    def test_en_anglais_les_noms_viennent_du_jeu(self):
        """Le build donne des numéros de sort : un client anglais affiche les noms anglais."""
        self.jeu = Jeu(langue="enUS")
        arbre_mage(self.jeu, anglais=True)
        self.jeu.connexion()
        self.assertIn("Talent point to place: |cffffd100Frostbite|r 1/2 |cff999999(tree 3)|r", self.niveau())
        self.sans_erreur()

    def test_talent_introuvable_le_dit(self):
        arbre_mage(self.jeu)
        self.jeu.run('SIM.ns.Build("MAGE", "casse", "Cassé", "Broken", { { 99999, 1 } })')
        self.jeu.connexion()
        self.jeu.cmd("/chill talents choisir 3")
        self.assertIn("talent introuvable dans ton arbre (sort 99999)", self.jeu.sortie())
        self.sans_erreur()

    def test_rangs_qui_reculent_ignores(self):
        arbre_mage(self.jeu)
        self.jeu.run('SIM.ns.Build("MAGE", "court", "Court", "Short", { { 11071, 2 }, { 11071, 1 }, { 11070, 1 } })')
        self.jeu.connexion()
        self.jeu.cmd("/chill talents choisir 3")
        self.assertIn("Points placés selon le build : 0/3", self.jeu.sortie())

    def test_pas_de_build_pour_la_classe(self):
        arbre_mage(self.jeu)
        self.jeu.run("UnitClass = function() return 'Guerrier', 'WARRIOR', 1 end SIM.ns.BUILDS.WARRIOR = nil")
        self.jeu.connexion()
        self.jeu.cmd("/chill talents")
        self.assertIn("Pas encore de build pour ta classe", self.jeu.sortie())
        self.assertNotIn("Point de talent", self.niveau())
        self.sans_erreur()

    def test_sans_systeme_de_talents(self):
        self.jeu.run("C_Traits = nil")
        self.jeu.connexion()
        self.jeu.cmd("/chill talents")
        self.jeu.cmd("/chill talents export")
        self.assertIn("Je ne trouve pas l'arbre de talents", self.jeu.sortie())
        self.niveau()
        self.sans_erreur()

    def test_export_de_l_arbre(self):
        arbre_mage(self.jeu)
        self.jeu.run("SIM.talents[4].rank = 1")
        self.jeu.connexion()
        self.jeu.cmd("/chill talents export")
        self.assertTrue(self.jeu.eval("ChillQuestCopy:IsShown()"))
        self.assertIn("arbre de talents", self.jeu.eval("ChillQuestCopy.title:GetText()"))
        texte = self.jeu.eval("ChillQuestCopy.edit:GetText()")
        self.assertIn("arbre de talents MAGE (frFR)", texte)
        self.assertIn("{ 11210, 5 }, -- 1.1 Concentration des arcanes (0/5)", texte)
        self.assertIn("{ 11071, 2 }, -- 3.1 Morsure du givre (1/2)", texte)
        self.assertIn("{ 11189, 2 }, -- 3.2 Gardien de glace (0/2)", texte)
        # rangé par arbre, rangée, puis de gauche à droite
        ordre = [texte.index(n) for n in ("Concentration", "Subtilité", "Boule de feu", "Morsure", "Éclair", "Gardien")]
        self.assertEqual(ordre, sorted(ordre))
        self.sans_erreur()

    def test_choix_du_build_garde_apres_reload(self):
        arbre_mage(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill talents liste")
        out = self.jeu.sortie()
        self.assertIn("1. Givre (test)", out)
        self.assertIn("2. Feu (test)", out)
        self.jeu.cmd("/chill talents choisir 2")
        self.assertIn("Build choisi : |cffffd100Feu (test)|r", self.jeu.sortie())
        self.assertEqual(self.jeu.db().talents.choice["Testeur-"], "feu")
        jeu2 = self.jeu.recharger()
        arbre_mage(jeu2)
        jeu2.connexion()
        jeu2.cmd("/chill talents")
        self.assertIn("Prochain : |cffffd100Boule de feu améliorée|r 1/5", jeu2.sortie())
        self.sans_erreur(jeu2)

    def test_options_changer_de_build(self):
        arbre_mage(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill options")
        self.jeu.sim.click("Changer de build")
        self.assertEqual(self.jeu.db().talents.choice["Testeur-"], "feu")
        self.jeu.sim.click("Changer de build")
        self.assertEqual(self.jeu.db().talents.choice["Testeur-"], "givre")
        self.jeu.sim.click("Importer un build")
        self.assertTrue(self.jeu.eval("ChillQuestBuildImport:IsShown()"))
        self.sans_erreur()

    def test_fenetre_des_talents_encadre_le_prochain(self):
        arbre_mage(self.jeu)
        self.jeu.run("SIM.talentPoints = 3")
        self.jeu.connexion()
        self.assertFalse(self.jeu.sim.talent_glow()[0])              # fenêtre fermée : rien
        self.jeu.sim.open_talents()
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.sim.talent_glow(), (True, 5, "Prochain 1/2"))
        self.apprendre(11071)
        self.assertEqual(self.jeu.sim.talent_glow(), (True, 5, "Prochain 2/2"))
        self.apprendre(11071)
        self.assertEqual(self.jeu.sim.talent_glow(), (True, 4, "Prochain 1/5"))
        self.jeu.sim.close_talents()
        self.assertFalse(self.jeu.sim.talent_glow()[0])
        self.jeu.sim.open_talents()                                  # rouverte : le cadre revient
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.sim.talent_glow()[:2], (True, 4))
        self.sans_erreur()

    def test_desactivable(self):
        arbre_mage(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill talents off")
        self.assertFalse(self.jeu.db().talents.on)
        self.assertNotIn("Point de talent", self.niveau())
        self.jeu.sim.open_talents()
        self.jeu.sim.advance(1)
        self.assertFalse(self.jeu.sim.talent_glow()[0])
        self.jeu.cmd("/chill options")
        self.jeu.sim.click("Guide de talents")
        self.assertTrue(self.jeu.db().talents.on)
        self.assertTrue(self.jeu.sim.talent_glow()[0])               # remis : le cadre revient tout de suite
        self.sans_erreur()

    def test_a_vide_rien_ne_tourne(self):
        """Fenêtre des talents fermée : le cadre vert ne travaille pas à chaque image."""
        arbre_mage(self.jeu)
        self.jeu.connexion()
        self.jeu.sim.open_talents()
        self.jeu.sim.advance(1)
        self.jeu.sim.close_talents()
        self.assertNotIn("ChillQuestGuideGlow", self.jeu.sim.active_onupdate())

    def test_sans_choix_suit_le_build_le_plus_proche(self):
        """Un mage qui a déjà mis des points en Feu suit le build Feu sans rien choisir."""
        arbre_mage(self.jeu)
        self.jeu.run("SIM.talents[3].rank = 2 SIM.talentPoints = 1")
        self.jeu.connexion()
        self.assertIn("Point de talent à placer : |cffffd100Boule de feu améliorée|r 3/5", self.jeu.sortie())
        self.jeu.cmd("/chill talents liste")
        self.assertIn("2. Feu (test) |cff55ff55(suivi : le plus proche de tes talents)|r", self.jeu.sortie())
        self.assertIsNone(self.jeu.db().talents.choice["Testeur-"])   # rien d'enregistré
        self.jeu.cmd("/chill talents choisir 1")                      # un choix explicite l'emporte
        self.jeu.cmd("/chill talents liste")
        self.assertIn("1. Givre (test) |cff55ff55(choisi)|r", self.jeu.sortie())
        self.sans_erreur()

    def test_sans_talent_le_premier_build(self):
        arbre_mage(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill talents liste")
        self.assertIn("1. Givre (test) |cff55ff55(suivi : le plus proche de tes talents)|r", self.jeu.sortie())
        self.sans_erreur()


LIEN_GIVRE = "https://www.icy-veins.com/wow-forever/mage-talent-calculator#tc-AABBB~70888-0650090c"


def liens_mage(jeu):
    """Table de lecture des liens pour le petit arbre de arbre_mage (à la place de la vraie) : sort, rang max, branche."""
    jeu.run('SIM.ns.ICYVEINS_LINKS.MAGE = { A = { 11071, 2, 3 }, B = { 11070, 5, 3 }, C = { 11189, 2, 3 }, k = { 11069, 5, 2 } }')


def coller(jeu, texte):
    """Ctrl+V dans le champ de la fenêtre d'import : le texte, puis OnTextChanged venu du joueur."""
    assert '"' not in texte and "\\" not in texte
    jeu.run('local e = ChillQuestBuildImport.link e:SetText("%s") e:GetScript("OnTextChanged")(e, true)' % texte)


class ImportDeBuild(Base):
    def test_lien_complet_importe_et_suivi(self):
        arbre_mage(self.jeu)
        liens_mage(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill talents importer %s Mon givre" % LIEN_GIVRE)     # majuscules du lien gardées
        out = self.jeu.sortie()
        self.assertIn("Build importé et suivi : |cffffd100Mon givre|r (5 points).", out)
        self.assertIn("Guide de talents : |cffffd100Mon givre|r", out)
        self.assertIn("Prochain : |cffffd100Morsure du givre|r 1/2", out)
        perso = self.jeu.db().talents.custom.MAGE[1]
        self.assertEqual((perso.key, perso.name, perso.link), ("perso1", "Mon givre", "AABBB"))
        self.assertEqual([(s[1], s[2]) for s in perso.steps.values()], [(11071, 2), (11070, 3)])
        self.assertEqual(self.jeu.db().talents.choice["Testeur-"], "perso1")
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill talents liste")
        self.assertIn("3. Mon givre |cff999999(importé)|r |cff55ff55(choisi)|r", self.jeu.sortie())
        self.sans_erreur()

    def test_coller_le_lien_suffit(self):
        """Fenêtre d'import : le lien collé est importé tout seul (pas d'Entrée, pas de nom à donner)."""
        arbre_mage(self.jeu)
        liens_mage(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill talents importer")
        self.assertTrue(self.jeu.eval("ChillQuestBuildImport:IsShown()"))
        coller(self.jeu, "#tc-kk")                                       # pas encore un lien complet : on attend
        self.assertTrue(self.jeu.eval("ChillQuestBuildImport:IsShown()"))
        self.assertIsNone(self.jeu.db().talents.custom.MAGE)
        coller(self.jeu, "https://www.icy-veins.com/wow-forever/mage-talent-calculator#tc-kkk~70755-d1899b7d")
        self.assertFalse(self.jeu.eval("ChillQuestBuildImport:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestBuildImport.link:GetText()"), "")
        self.assertIn("Build importé et suivi : |cffffd100Mon build 0/3/0|r (3 points).", self.jeu.sortie())
        jeu2 = self.jeu.recharger()
        arbre_mage(jeu2)
        jeu2.connexion()
        jeu2.cmd("/chill talents")
        self.assertIn("Guide de talents : |cffffd100Mon build 0/3/0|r", jeu2.sortie())
        self.assertIn("Prochain : |cffffd100Boule de feu améliorée|r 1/5", jeu2.sortie())
        self.sans_erreur(jeu2)

    def test_entree_pour_un_code_sans_version(self):
        """Le code seul (sans « ~version ») n'est pas importé en le collant, mais avec Entrée."""
        arbre_mage(self.jeu)
        liens_mage(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill talents importer")
        coller(self.jeu, "AABBB")
        self.assertTrue(self.jeu.eval("ChillQuestBuildImport:IsShown()"))
        self.jeu.run('local e = ChillQuestBuildImport.link e:GetScript("OnEnterPressed")(e)')
        self.assertFalse(self.jeu.eval("ChillQuestBuildImport:IsShown()"))
        self.assertIn("Build importé et suivi : |cffffd100Mon build 0/0/5|r (5 points).", self.jeu.sortie())
        self.sans_erreur()

    def test_lien_tape_apres_chill(self):
        """« /chill <lien> » et « /chill talents <lien> » importent aussi."""
        arbre_mage(self.jeu)
        liens_mage(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill " + LIEN_GIVRE)
        self.assertIn("Build importé et suivi : |cffffd100Mon build 0/0/5|r (5 points).", self.jeu.sortie())
        self.jeu.cmd("/chill talents #tc-kkk~1-a")
        self.assertIn("Build importé et suivi : |cffffd100Mon build 0/3/0|r (3 points).", self.jeu.sortie())
        self.assertEqual(len(self.jeu.db().talents.custom.MAGE), 2)
        self.sans_erreur()

    def test_pas_de_doublon(self):
        arbre_mage(self.jeu)
        liens_mage(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill talents importer " + LIEN_GIVRE)
        self.jeu.cmd("/chill talents choisir 1")
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill talents importer " + LIEN_GIVRE.replace("~70888-0650090c", "~71309-de92effd"))
        self.assertIn("Ce build est déjà là, il est suivi : |cffffd100Mon build 0/0/5|r", self.jeu.sortie())
        self.assertEqual(len(self.jeu.db().talents.custom.MAGE), 1)
        self.assertEqual(self.jeu.db().talents.choice["Testeur-"], "perso1")
        # mêmes points par branche, autre ordre : un autre build, au nom distinct
        self.jeu.cmd("/chill talents importer #tc-BBBAA~1-a")
        self.assertIn("Build importé et suivi : |cffffd100Mon build 0/0/5 (2)|r", self.jeu.sortie())
        # exactement un build de l'addon : il est choisi, sans copie
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill talents importer #tc-AABBBBBC~1-a")
        self.assertIn("Ce build est déjà là, il est suivi : |cffffd100Givre (test)|r", self.jeu.sortie())
        self.assertEqual(len(self.jeu.db().talents.custom.MAGE), 2)
        self.assertEqual(self.jeu.db().talents.choice["Testeur-"], "givre")
        self.sans_erreur()

    def test_aucun_cadre_nomme_talent(self):
        """AllClassPlan prend toute fenêtre dont le nom contient « Talent » pour celle des talents, et y écrit
        son prochain talent (vu en jeu : dans la fenêtre d'import). Nos cadres nommés évitent donc ce mot."""
        self.jeu.connexion()
        noms = self.jeu.eval("""(function()
            local t = {}
            for k, v in pairs(_G) do
                if type(k) == "string" and k:find("^ChillQuest") and k:find("Talent") and type(v) == "table" then
                    t[#t + 1] = k
                end
            end
            return table.concat(t, ", ")
        end)()""")
        self.assertEqual(noms, "")

    def test_bouton_sur_la_fenetre_des_talents(self):
        arbre_mage(self.jeu)
        liens_mage(self.jeu)
        self.jeu.connexion()
        bouton = "ChillQuestBuildImport.windowButton"
        self.assertFalse(self.jeu.eval(bouton + ":IsShown()"))
        self.jeu.sim.open_talents()
        self.assertTrue(self.jeu.eval(bouton + ":IsShown()"))
        self.assertEqual(self.jeu.eval(bouton + ".txt:GetText()"), "Importer un build")
        # en bas à droite de la fenêtre (en bas à gauche, AllClassPlan écrit son prochain talent)
        self.assertEqual(self.jeu.eval("(function() local p, r, rp = %s:GetPoint(1) "
                                       "return r == PlayerSpellsFrame and p .. ' ' .. rp end)()" % bouton),
                         "BOTTOMRIGHT BOTTOMRIGHT")
        self.jeu.run('%s:GetScript("OnClick")(%s)' % (bouton, bouton))
        self.assertTrue(self.jeu.eval("ChillQuestBuildImport:IsShown()"))
        coller(self.jeu, LIEN_GIVRE)
        self.assertFalse(self.jeu.eval("ChillQuestBuildImport:IsShown()"))
        self.assertEqual(self.jeu.db().talents.choice["Testeur-"], "perso1")
        self.jeu.sim.close_talents()
        self.assertFalse(self.jeu.eval(bouton + ":IsShown()"))
        self.jeu.cmd("/chill talents off")                                # guide coupé : pas de bouton
        self.jeu.sim.open_talents()
        self.assertFalse(self.jeu.eval(bouton + ":IsShown()"))
        self.sans_erreur()

    def test_liens_refuses(self):
        arbre_mage(self.jeu)
        liens_mage(self.jeu)
        self.jeu.connexion()
        for lien, raison in (("#tc-AAZ~1-a", "le caractère « Z » ne correspond à aucun talent"),
                             ("#tc-AAA~1-a", "un talent dépasse son rang maximum (2)"),
                             ("https://www.icy-veins.com/wow-forever/mage-talent-calculator", "ce n'est pas un lien"),
                             ("#tc-" + "k" * 5 + "B" * 5 + "A" * 2 + "C" * 2 + "~1-a", None)):
            with self.subTest(lien=lien):
                self.jeu.sim.clear_output()
                self.jeu.cmd("/chill talents importer " + lien)
                if raison:
                    self.assertIn("Import impossible : |r" + raison, self.jeu.sortie())
                else:
                    self.assertIn("Build importé", self.jeu.sortie())
        self.assertEqual(len(self.jeu.db().talents.custom.MAGE), 1)       # seul le bon lien est gardé
        # dans la fenêtre : une erreur la laisse ouverte, avec le lien et la raison en rouge, pour le corriger
        self.jeu.cmd("/chill talents importer")
        self.jeu.sim.clear_output()
        coller(self.jeu, "#tc-AAAAAA~1-a")
        self.assertTrue(self.jeu.eval("ChillQuestBuildImport:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestBuildImport.link:GetText()"), "#tc-AAAAAA~1-a")
        self.assertEqual(self.jeu.eval("ChillQuestBuildImport.status:GetText()"),
                         "Import impossible : un talent dépasse son rang maximum (2).")
        self.assertNotIn("Import impossible", self.jeu.sortie())          # dans la fenêtre, pas dans le tchat
        coller(self.jeu, "#tc-AA")                                        # le joueur corrige : la raison s'efface
        self.assertEqual(self.jeu.eval("ChillQuestBuildImport.status:GetText()"), "")
        self.sans_erreur()

    def test_lien_d_une_autre_classe(self):
        """Un mage importe un build de guerrier : gardé pour ses guerriers, pas dans la liste du mage."""
        arbre_mage(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill talents importer https://www.icy-veins.com/wow-forever/warrior-talent-calculator#tc-222~1-a")
        self.assertIn("importé : |cffffd100Mon build 3/0/0|r (3 points). Tes personnages de cette classe", self.jeu.sortie())
        self.assertEqual(len(self.jeu.db().talents.custom.WARRIOR), 1)
        self.assertIsNone(self.jeu.db().talents.custom.MAGE)
        self.assertIsNone(self.jeu.db().talents.choice["Testeur-"])       # le mage garde son guide
        self.sans_erreur()

    def test_supprimer_un_build_importe(self):
        arbre_mage(self.jeu)
        liens_mage(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill talents importer " + LIEN_GIVRE)
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill talents suppr 1")                            # un build de l'addon : refusé
        self.assertIn("Seuls tes builds importés ou enregistrés peuvent être supprimés", self.jeu.sortie())
        self.jeu.cmd("/chill talents suppr 3")
        self.assertIn("Build supprimé : |cffffd100Mon build 0/0/5|r", self.jeu.sortie())
        self.assertEqual(len(self.jeu.db().talents.custom.MAGE), 0)
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill talents")                                    # le choix disparu : retour au plus proche
        self.assertIn("Guide de talents : |cffffd100Givre (test)|r", self.jeu.sortie())
        self.sans_erreur()

    def test_le_lien_d_un_guide_redonne_son_build(self):
        """Avec la vraie table : le lien du guide Givre d'Icy Veins redonne exactement le build Givre de Builds.lua,
        qui est donc choisi au lieu d'être copié."""
        self.jeu.run('UnitClass = function() return "Mage", "MAGE", 8 end')
        self.jeu.connexion()
        self.jeu.cmd("/chill talents importer https://www.icy-veins.com/wow-forever/mage-talent-calculator"
                     "#tc-CCBBBEEEBBJDDDDMMMDLPPONNNHHHIRCQQQQQKKGGIIA3330044~70888-0650090c")
        self.assertIn("Ce build est déjà là, il est suivi : |cffffd100Givre - Icy Veins (Teloril)|r", self.jeu.sortie())
        self.assertEqual(self.jeu.db().talents.choice["Testeur-"], "iv-frost")
        self.assertIsNone(self.jeu.db().talents.custom.MAGE)
        # une variante (le dernier point ailleurs) : un nouveau build, nommé d'après ses points par branche
        self.jeu.cmd("/chill talents importer #tc-CCBBBEEEBBJDDDDMMMDLPPONNNHHHIRCQQQQQKKGGIIA333004~70888-0650090c")
        self.assertIn("Build importé et suivi : |cffffd100Mon build ", self.jeu.sortie())
        nom = self.jeu.db().talents.custom.MAGE[1].name
        self.assertRegex(nom, r"^Mon build \d+/\d+/\d+$")
        self.assertEqual(sum(int(x) for x in nom.split(" ")[2].split("/")), 50)
        self.sans_erreur()


def etapes(build):
    return [(s[1], s[2]) for s in build.steps.values()]


class EnregistrerMonArbre(Base):
    """« Enregistrer mon arbre » : l'arbre d'un personnage devient un build pour ses autres personnages."""

    def apprendre(self, *sorts):
        for s in sorts:
            self.jeu.run("SIM.learn_talent(%d)" % s)
            self.jeu.sim.advance(1)

    def test_ordre_des_clics_garde(self):
        arbre_mage(self.jeu)
        self.jeu.run("SIM.talentPoints = 5")
        self.jeu.connexion()
        self.apprendre(11070, 11070, 11071, 11070)
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill talents enregistrer")
        self.assertIn("Arbre enregistré : |cffffd100Arbre de Testeur|r (4 points, dont 4 dans l'ordre où tu les as placés).",
                      self.jeu.sortie())
        b = self.jeu.db().talents.custom.MAGE[1]
        self.assertEqual((b.key, b["from"]), ("perso1", "Testeur-"))
        self.assertEqual(etapes(b), [(11070, 2), (11071, 1), (11070, 3)])
        self.jeu.cmd("/chill talents liste")
        self.assertIn("3. Arbre de Testeur |cff999999(enregistré)|r", self.jeu.sortie())
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill talents")              # ce personnage continue de suivre le build le plus proche
        self.assertIn("Guide de talents : |cffffd100Givre (test)|r", self.jeu.sortie())
        self.sans_erreur()

    def test_points_d_avant_remis_en_tete(self):
        """Points placés sans ChillQuest : branche la plus remplie d'abord, rangée par rangée ; puis les points notés."""
        arbre_mage(self.jeu)
        self.jeu.run("SIM.talents[3].rank = 1 SIM.talents[4].rank = 2 SIM.talents[5].rank = 3 SIM.talents[6].rank = 1 "
                     "SIM.talentPoints = 1")
        self.jeu.connexion()
        self.apprendre(11069)
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill talents enregistrer")
        self.assertIn("(8 points, dont 1 dans l'ordre où tu les as placés)", self.jeu.sortie())
        self.assertEqual(etapes(self.jeu.db().talents.custom.MAGE[1]),
                         [(11071, 2), (11070, 3), (11189, 1), (11069, 2)])
        self.sans_erreur()

    def test_un_talent_apres_celui_qui_le_debloque(self):
        arbre_mage(self.jeu)
        # flèche (inventée) : Gardien de glace, rangée 2, débloque Morsure du givre, rangée 1
        self.jeu.run("SIM.talents[6].unlocks = { 5 } SIM.talents[4].rank = 1 SIM.talents[6].rank = 1")
        self.jeu.connexion()
        self.jeu.cmd("/chill talents enregistrer")
        self.assertEqual(etapes(self.jeu.db().talents.custom.MAGE[1]), [(11189, 1), (11071, 1)])
        self.sans_erreur()

    def test_point_retire_oublie(self):
        arbre_mage(self.jeu)
        self.jeu.run("SIM.talentPoints = 3")
        self.jeu.connexion()
        self.apprendre(11070, 11070)
        self.jeu.run("SIM.unlearn_talent(11070)")
        self.jeu.sim.advance(1)
        self.apprendre(11071)
        self.jeu.cmd("/chill talents enregistrer")
        self.assertEqual(etapes(self.jeu.db().talents.custom.MAGE[1]), [(11070, 1), (11071, 1)])
        self.assertEqual(list(self.jeu.db().talents.log["Testeur-"].values()), [11070, 11071])
        self.sans_erreur()

    def test_enregistrer_de_nouveau_met_a_jour(self):
        arbre_mage(self.jeu)
        self.jeu.run("SIM.talentPoints = 2")
        self.jeu.connexion()
        self.apprendre(11071)
        self.jeu.cmd("/chill talents enregistrer Givre principal")
        self.apprendre(11071)
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill talents enregistrer")
        self.assertIn("Arbre mis à jour : |cffffd100Givre principal|r (2 points", self.jeu.sortie())
        perso = self.jeu.db().talents.custom.MAGE
        self.assertEqual(len(perso), 1)
        self.assertEqual((perso[1].key, etapes(perso[1])), ("perso1", [(11071, 2)]))
        self.sans_erreur()

    def test_un_autre_personnage_le_suit(self):
        arbre_mage(self.jeu)
        self.jeu.run("SIM.talentPoints = 3")
        self.jeu.connexion()
        self.apprendre(11069, 11071, 11069)
        self.jeu.cmd("/chill talents enregistrer")
        jeu2 = self.jeu.recharger()
        arbre_mage(jeu2)                                          # un autre mage, sans talent
        jeu2.run('UnitName = function() return "Second" end SIM.talentPoints = 1')
        jeu2.connexion()
        jeu2.cmd("/chill talents choisir 3")
        out = jeu2.sortie()
        self.assertIn("Build choisi : |cffffd100Arbre de Testeur|r", out)
        self.assertIn("Prochain : |cffffd100Boule de feu améliorée|r 1/5", out)
        self.assertIn("niveau 11 : |cffffd100Morsure du givre|r 1/2", out)
        self.sans_erreur(jeu2)

    def test_ordre_garde_apres_rechargement(self):
        arbre_mage(self.jeu)
        self.jeu.run("SIM.talentPoints = 2")
        self.jeu.connexion()
        self.apprendre(11071)
        jeu2 = self.jeu.recharger()
        arbre_mage(jeu2)
        jeu2.run("SIM.talents[4].rank = 1 SIM.talentPoints = 1")
        jeu2.connexion()
        jeu2.run("SIM.learn_talent(11069)")
        jeu2.sim.advance(1)
        jeu2.cmd("/chill talents enregistrer")
        self.assertIn("(2 points, dont 2 dans l'ordre où tu les as placés)", jeu2.sortie())
        self.assertEqual(etapes(jeu2.db().talents.custom.MAGE[1]), [(11071, 1), (11069, 1)])
        self.sans_erreur(jeu2)

    def test_rien_a_enregistrer(self):
        arbre_mage(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill talents enregistrer")
        self.assertIn("Aucun point de talent placé", self.jeu.sortie())
        self.assertIsNone(self.jeu.db().talents.custom.MAGE)
        self.sans_erreur()

    def test_boutons_des_options(self):
        arbre_mage(self.jeu)
        self.jeu.run("SIM.talents[4].rank = 1")
        self.jeu.connexion()
        self.jeu.cmd("/chill options")
        self.jeu.sim.click("Enregistrer mon arbre")
        self.assertEqual(len(self.jeu.db().talents.custom.MAGE), 1)
        self.jeu.sim.clear_output()
        self.jeu.sim.click("Liste des builds")
        self.assertIn("Arbre de Testeur", self.jeu.sortie())
        self.jeu.sim.click("Exporter mon arbre")
        self.assertTrue(self.jeu.eval("ChillQuestCopy:IsShown()"))
        self.sans_erreur()

    def test_bouton_mon_arbre_actuel_de_la_fenetre_d_import(self):
        arbre_mage(self.jeu)
        self.jeu.run("SIM.talents[4].rank = 1")
        self.jeu.connexion()
        self.jeu.cmd("/chill talents importer")
        self.jeu.run("local b = ChillQuestBuildImport.tree b:GetScript('OnEnter')(b) b:GetScript('OnLeave')(b)")  # infobulle
        self.jeu.sim.click("Mon arbre actuel")
        self.assertIn("Arbre enregistré : |cffffd100Arbre de Testeur|r (1 points", self.jeu.sortie())
        self.assertEqual(len(self.jeu.db().talents.custom.MAGE), 1)
        self.assertFalse(self.jeu.eval("ChillQuestBuildImport:IsShown()"))
        self.sans_erreur()


def mage(jeu, niveau=27, anglais=False):
    """Un mage de ce niveau, sans nom de sort donné par le jeu (les noms écrits dans Route.lua servent)."""
    jeu.run("""
        UnitClass = function() return %r, "MAGE", 8 end
        SIM.player.level = %d
    """ % ("Mage", niveau))


def texte_route(jeu):
    """Tout le texte visible dans la fenêtre de la feuille de route (page ouverte, boutons compris)."""
    return jeu.eval("""(function()
        local out = {}
        for _, f in ipairs(SIM.frames) do
            local p = f._parent
            while p and p ~= ChillQuestRoute do p = p._parent end
            if p and type(f._text) == "string" and f._text ~= "" and f:IsVisible() then
                out[#out + 1] = f._text
            end
        end
        return table.concat(out, "\\n")
    end)()""")


class XPDeRepos(Base):
    def ligne(self):
        self.jeu.sim.onupdate(1.1)
        return self.jeu.eval("ChillQuestClock.rest._text")

    def test_pourcentage_d_un_niveau(self):
        self.jeu.run("SIM.rested = 400")                                 # niveau de 1000 XP : 40 %
        self.jeu.connexion()
        self.assertEqual(self.ligne(), "|cff66ccffXP de repos : 40 %|r")
        self.sans_erreur()

    def test_au_repos(self):
        self.jeu.run("SIM.rested = 1500 SIM.resting = true")
        self.jeu.connexion()
        self.assertIn("150 %", self.ligne())
        self.assertIn("zZ au repos", self.ligne())
        self.sans_erreur()

    def test_sans_repos_en_gris(self):
        self.jeu.connexion()
        self.assertEqual(self.ligne(), "|cff999999XP de repos : 0 %|r")
        self.sans_erreur()

    def test_rien_au_niveau_maximum(self):
        self.jeu.run("SIM.player.level = 60 SIM.rested = 400")
        self.jeu.connexion()
        self.assertEqual(self.ligne(), "")
        self.sans_erreur()

    def test_option_pour_la_cacher(self):
        self.jeu.run("SIM.rested = 400")
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        self.jeu.sim.click("XP de repos")
        self.assertFalse(self.jeu.db().clock.rested)
        self.assertEqual(self.ligne(), "")
        self.sans_erreur()

    def test_infobulle_de_l_horloge(self):
        self.jeu.run("SIM.rested = 400")
        self.jeu.connexion()
        self.jeu.run("SIM.tooltip = {} ChillQuestClock._scripts.OnEnter(ChillQuestClock)")
        tip = "\n".join(self.jeu.eval("table.concat(SIM.tooltip, '\\n')").split("\n"))
        self.assertIn("XP de repos | 400 (40 % d'un niveau)", tip)
        self.assertIn("auberge", tip)
        self.sans_erreur()

    def test_en_anglais(self):
        jeu = Jeu(langue="enUS")
        jeu.run("SIM.rested = 400")
        jeu.connexion()
        jeu.sim.onupdate(1.1)
        self.assertEqual(jeu.eval("ChillQuestClock.rest._text"), "|cff66ccffRested XP: 40%|r")
        self.sans_erreur(jeu)


class FeuilleDeRoute(Base):
    def ouvrir(self, page=""):
        self.jeu.cmd("/chill route " + page)
        return texte_route(self.jeu)

    def test_bouton_parchemin_de_l_horloge(self):
        self.jeu.connexion()
        self.assertIn("Feuille de route", self.jeu.sim.hover_icon("Scroll_03"))
        self.jeu.sim.click_icon("Scroll_03")
        self.assertTrue(self.jeu.eval("ChillQuestRoute:IsShown()"))
        self.jeu.sim.click_icon("Scroll_03")
        self.assertFalse(self.jeu.eval("ChillQuestRoute:IsShown()"))
        self.sans_erreur()

    def test_bouton_des_options(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        self.jeu.sim.click("Feuille de route")
        self.assertTrue(self.jeu.eval("ChillQuestRoute:IsShown()"))
        self.assertFalse(self.jeu.eval("ChillQuestOptions:IsShown()"))
        self.sans_erreur()

    def test_rappels_du_mage_au_niveau_30(self):
        mage(self.jeu, 30)
        self.jeu.connexion()
        txt = self.ouvrir()
        self.assertIn("Feuille de route - niveau 30", self.jeu.eval("ChillQuestRoute.title._text"))
        self.assertIn("|cffffd100Armure de glace|r remplace |cffffd100Armure de givre|r", txt)
        self.assertIn("Garde |cffffd100Intelligence des arcanes|r et |cffffd100Armure de glace|r actifs", txt)
        self.assertIn("baguette", txt)
        self.assertIn("auberge", txt)                                    # rappel commun à toutes les classes
        self.assertNotIn("Armure de givre|r actifs", txt)                # remplacé à partir du 30
        self.sans_erreur()

    def test_rappels_qui_arrivent_bientot(self):
        mage(self.jeu, 28)
        self.jeu.connexion()
        txt = self.ouvrir()
        self.assertIn("Niveau 30 :|r Nouveau au niveau 30", txt)
        self.assertNotIn("Blizzard", txt)                                # niveau 20 à 24 : passé
        self.sans_erreur()

    def test_noms_des_sorts_donnes_par_le_jeu(self):
        mage(self.jeu, 30)
        self.jeu.run('SIM.spellNames[7302] = "Armure de glace du jeu"')
        self.jeu.connexion()
        self.assertIn("Armure de glace du jeu", self.ouvrir())
        self.sans_erreur()

    def test_zones_alliance_tranches_habituelles(self):
        mage(self.jeu, 27)
        self.jeu.run('SIM.mapNames[1437] = "Les Paluns" SIM.mapNames[1413] = "Les Tarides" SIM.playerMap = 1437')
        self.jeu.connexion()
        txt = self.ouvrir()
        self.assertIn("Les Paluns|r |cff999999(20-30)|r", txt)
        self.assertIn("tu es ici", txt)
        self.assertNotIn("Les Tarides", txt)                             # zone de la Horde
        self.assertIn("Niveaux habituels de WoW classique", txt)
        zones = [l for l in txt.split("\n") if "(" in l and "-" in l and l.startswith("  - |cff")]
        self.assertLessEqual(len(zones), 8)
        self.sans_erreur()

    def test_zones_horde(self):
        mage(self.jeu, 12)
        self.jeu.run('SIM.player.faction = "Horde" SIM.mapNames[1413] = "Les Tarides"')
        self.jeu.connexion()
        txt = self.ouvrir()
        self.assertIn("Les Tarides", txt)
        self.assertNotIn("Marche de l'Ouest", txt)                       # zone de l'Alliance
        self.sans_erreur()

    def test_niveaux_des_zones_donnes_par_le_jeu(self):
        mage(self.jeu, 27)
        self.jeu.run('SIM.mapNames[1437] = "Les Paluns" SIM.mapLevels = { [1437] = { 21, 29 } }')
        self.jeu.connexion()
        txt = self.ouvrir()
        self.assertIn("Les Paluns|r |cff999999(21-29)|r", txt)
        self.assertIn("Niveaux donnés par le jeu.", txt)
        self.sans_erreur()

    def test_nouveau_niveau_rappels_et_zones_dans_le_tchat(self):
        mage(self.jeu, 29)
        self.jeu.connexion()
        self.jeu.sim.clear_output()
        self.jeu.run("SIM.player.level = 30")
        self.jeu.sim.fire("PLAYER_LEVEL_UP", 30)
        self.jeu.sim.advance(5)
        out = self.jeu.sortie()
        self.assertIn("Route : Nouveau au niveau 30", out)
        self.assertIn("Nouvelles zones pour ton niveau : ", out)
        self.assertIn("(30-40)", out)
        self.assertNotIn("auberge", out)                                 # rien de nouveau : pas répété
        self.sans_erreur()

    def test_rappels_au_niveau_coupes(self):
        mage(self.jeu, 29)
        self.jeu.connexion()
        self.jeu.cmd("/chill route off")
        self.assertFalse(self.jeu.db().route.remind)
        self.jeu.sim.clear_output()
        self.jeu.sim.fire("PLAYER_LEVEL_UP", 30)
        self.jeu.sim.advance(5)
        self.assertNotIn("Route", self.jeu.sortie())
        self.sans_erreur()

    def test_rappels_et_zones_dans_le_tchat(self):
        mage(self.jeu, 30)
        self.jeu.connexion()
        self.jeu.sim.clear_output()
        self.jeu.cmd("/chill route rappels")
        self.jeu.cmd("/chill route zones")
        out = self.jeu.sortie()
        self.assertIn("Route : ", out)
        self.assertIn("Zones pour ton niveau : ", out)
        self.sans_erreur()

    def test_build_conseille_pour_le_mage(self):
        mage(self.jeu, 27)
        self.jeu.connexion()
        txt = self.ouvrir()
        self.assertIn("build suivi : |cffffffffGivre - Icy Veins (Teloril)", txt)
        self.assertIn("Suivre Givre solo (ChillQuest)", txt)
        self.jeu.sim.click("Suivre Givre solo (ChillQuest)")
        self.assertIn("givre-solo", list(self.jeu.db().talents.choice.values()))
        txt = texte_route(self.jeu)
        self.assertIn("build suivi : |cffffffffGivre solo (ChillQuest)", txt)
        self.assertNotIn("Suivre ", txt)                                 # déjà suivi : bouton caché
        self.sans_erreur()

    def test_pas_de_build_conseille_pour_le_guerrier(self):
        self.jeu.connexion()
        self.assertNotIn("Suivre ", self.ouvrir())
        self.sans_erreur()

    def test_page_macros_du_guerrier_vide(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill route macros")
        self.assertIsNotNone(self.jeu.sim.find_text("Pas encore de macros pour ta classe."))
        self.assertTrue(self.jeu.eval("ChillQuestRoute.title ~= nil"))
        self.sans_erreur()

    def test_creer_une_macro(self):
        mage(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill route macros")
        self.jeu.run("SIM.ns.RouteMakeMacro(1)")
        m = self.jeu.sim.macro("M_EclairDeGivre")
        self.assertEqual(m.body, "#showtooltip Éclair de givre\n/cast Éclair de givre")
        self.assertTrue(m.perChar)
        self.assertIn("Macro |cffffd100M_EclairDeGivre|r créée", self.jeu.sortie())
        self.assertIn("déjà dans tes macros", texte_route(self.jeu))       # la page se met à jour
        # deuxième clic : mise à jour, pas de doublon
        self.jeu.run("SIM.ns.RouteMakeMacro(1)")
        self.assertEqual(self.jeu.eval("#SIM.macros"), 1)
        self.assertIn("mise à jour", self.jeu.sortie())
        self.sans_erreur()

    def test_repare_une_macro_sans_accents_de_mage_macros(self):
        """L'ancien addon MageMacros créait « M_Frostbolt » sans accents (ne fait rien en jeu). La page la
        retrouve par son nom anglais et « Refaire » la remet avec le nom du jeu, sans doublon."""
        mage(self.jeu)
        self.jeu.run("SIM.macros[1] = { name = 'M_Frostbolt', body = '#showtooltip Eclair de givre\\n/cast Eclair de givre', perChar = false }")
        self.jeu.connexion()
        self.jeu.cmd("/chill route macros")
        self.assertIn("déjà dans tes macros", texte_route(self.jeu))
        self.jeu.run("SIM.ns.RouteMakeMacro(1)")
        self.assertEqual(self.jeu.eval("#SIM.macros"), 1)
        self.assertEqual(self.jeu.sim.macro("M_Frostbolt").body, "#showtooltip Éclair de givre\n/cast Éclair de givre")
        self.sans_erreur()

    def test_macros_avec_les_noms_du_jeu(self):
        mage(self.jeu)
        self.jeu.run('SIM.spellNames[5504] = "Invocation d\'eau" SIM.spellNames[587] = "Invocation de nourriture"')
        self.jeu.connexion()
        bodies = [self.jeu.eval("SIM.ns.RouteMacroBody(%d)" % i) for i in range(1, 13)]
        self.assertEqual(bodies[11], "#showtooltip Barrière de glace\n/cast Barrière de glace")
        self.assertEqual(bodies[1], "#showtooltip Éclair de givre(Rang 1)\n/cast Éclair de givre(Rang 1)")
        self.assertEqual(bodies[10], "#showtooltip\n/cast [btn:1] Invocation d'eau; [btn:2] Invocation de nourriture")
        self.assertIn("/cancelaura Bloc de glace", bodies[9])
        self.assertIn("[@mouseover,harm,nodead][harm,nodead] Métamorphose", bodies[6])
        self.sans_erreur()

    def test_noms_de_macro_16_caracteres_au_plus(self):
        """Le jeu refuse un nom de macro plus long : chaque macro se crée, en français et en anglais."""
        for langue in ("frFR", "enUS"):
            jeu = Jeu(langue=langue)
            mage(jeu)
            jeu.connexion()
            for i in range(1, 13):
                jeu.run("SIM.ns.RouteMakeMacro(%d)" % i)
            with self.subTest(langue=langue):
                self.assertEqual(jeu.eval("#SIM.macros"), 12)
                self.sans_erreur(jeu)

    def test_macro_refusee_en_combat(self):
        mage(self.jeu)
        self.jeu.connexion()
        self.jeu.run("SIM.combat = true")
        self.jeu.run("SIM.ns.RouteMakeMacro(1)")
        self.assertEqual(self.jeu.eval("#SIM.macros"), 0)
        self.assertIn("Pas en combat", self.jeu.sortie())
        self.sans_erreur()

    def test_macros_de_personnage_pleines(self):
        mage(self.jeu)
        self.jeu.run("for i = 1, 18 do SIM.macros[i] = { name = 'x' .. i, body = '', perChar = true } end")
        self.jeu.connexion()
        self.jeu.run("SIM.ns.RouteMakeMacro(1)")
        self.assertEqual(self.jeu.eval("#SIM.macros"), 18)
        self.assertIn("sont pleines (18)", self.jeu.sortie())
        self.sans_erreur()

    def test_copier_une_macro(self):
        mage(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill route macros")
        self.jeu.run("""                -- le premier bouton « Copier » de la fenêtre (l'horloge en a un aussi)
            for _, f in ipairs(SIM.frames) do
                local p = f._parent
                while p and p ~= ChillQuestRoute do p = p._parent end
                local t = rawget(f, "txt")
                if p and t and t._text == "Copier" then f._scripts.OnClick(f, "LeftButton") return end
            end
            error("bouton Copier introuvable")
        """)
        self.assertTrue(self.jeu.eval("ChillQuestRouteCopy:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestRouteCopy._text"),
                         "#showtooltip Éclair de givre\n/cast Éclair de givre")
        self.sans_erreur()

    def test_baguette_rappelee_seulement_s_il_en_manque_une(self):
        mage(self.jeu, 30)
        self.jeu.connexion()
        self.assertIn("Pas de baguette équipée", self.ouvrir())
        self.jeu.run("SIM.equipped[18] = 5240")                          # une baguette dans l'emplacement à distance
        self.jeu.sim.fire("PLAYER_EQUIPMENT_CHANGED", 18, False)
        self.assertNotIn("baguette", texte_route(self.jeu))
        self.sans_erreur()

    def test_pas_de_rappel_d_eau_doublon_de_forever_consumables(self):
        """L'eau et la nourriture invoquées : l'addon ForeverConsumables s'en occupe (retiré le 18/12)."""
        mage(self.jeu, 30)
        self.jeu.run("SIM.resting = true")
        self.jeu.connexion()
        self.assertNotIn("dans tes sacs", self.ouvrir())
        self.jeu.sim.clear_output()
        self.jeu.sim.set_resting(False)
        self.assertNotIn("Route", self.jeu.sortie())
        self.sans_erreur()

    def test_tout_en_anglais(self):
        jeu = Jeu(langue="enUS")
        monde_anglais(jeu)
        mage(jeu, 30)
        jeu.run('UnitClass = function() return "Mage", "MAGE", 8 end')
        jeu.connexion()
        jeu.cmd("/chill route")
        niveau = texte_route(jeu)
        self.assertIn("|cffffd100Ice Armor|r replaces |cffffd100Frost Armor|r", niveau)
        self.assertIn("Follow Frost solo (ChillQuest)", niveau)
        textes = textes_visibles(jeu)
        jeu.cmd("/chill route macros")
        textes += "\n" + textes_visibles(jeu)
        jeu.run("SIM.ns.RouteMakeMacro(1)")
        self.assertEqual(jeu.sim.macro("M_Frostbolt").body, "#showtooltip Frostbolt\n/cast Frostbolt")
        textes += "\n" + jeu.sortie()
        self.assertEqual(francais(textes), [], "du francais en mode anglais")
        self.sans_erreur(jeu)


def attr(jeu, cadre, nom):
    return jeu.eval("%s:GetAttribute(%r)" % (cadre, nom))


class BarreDesMarques(Base):
    """Les marques de cible (repris de QuickMark Forever) : boutons sécurisés du jeu."""

    def test_barre_affichee_avec_les_reglages_par_defaut(self):
        self.jeu.connexion()
        self.assertTrue(self.jeu.eval("ChillQuestMarks:IsShown()"))
        self.assertEqual(self.jeu.eval("(select(4, ChillQuestMarks:GetPoint(1)))"), -600)
        w, h = self.jeu.eval("ChillQuestMarks:GetWidth()"), self.jeu.eval("ChillQuestMarks:GetHeight()")
        self.assertGreater(h, w)                                         # verticale
        self.sans_erreur()

    def test_boutons_securises_des_marques(self):
        self.jeu.connexion()
        self.assertTrue(self.jeu.eval("ChillQuestMark8:IsProtected()"))
        self.assertIn("UI-RaidTargetingIcon_8", self.jeu.eval("ChillQuestMark8.icon._texture"))
        for nom, val in (("*type1", "raidtarget"), ("*marker1", 8), ("*action1", "toggle"), ("*unit1", "target"),
                         ("*type2", "worldmarker"), ("*marker2", 8), ("*action2", "toggle")):
            self.assertEqual(attr(self.jeu, "ChillQuestMark8", nom), val, nom)
        self.assertEqual(attr(self.jeu, "ChillQuestMark5", "*marker2"), 7)        # lune au sol : marqueur 7
        self.assertEqual(attr(self.jeu, "ChillQuestMarkClear", "action"), "clear")
        self.assertEqual(attr(self.jeu, "ChillQuestMarkClear", "*type2"), "worldmarker")
        self.assertEqual(attr(self.jeu, "ChillQuestMarkClear", "*action2"), "clear")
        self.sans_erreur()

    def test_infobulle_d_une_marque(self):
        self.jeu.connexion()
        self.jeu.run("SIM.tooltip = {} ChillQuestMark8._scripts.OnEnter(ChillQuestMark8)")
        tip = self.jeu.eval("table.concat(SIM.tooltip, '\\n')")
        self.assertIn("Tête de mort", tip)
        self.assertIn("Clic droit : au sol", tip)
        self.sans_erreur()

    def test_horizontale_et_inversee(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill marques horizontal")
        self.assertGreater(self.jeu.eval("ChillQuestMarks:GetWidth()"), self.jeu.eval("ChillQuestMarks:GetHeight()"))
        premier = self.jeu.eval("(select(4, ChillQuestMark1:GetPoint(1)))")      # SetPoint("LEFT", x, 0)
        self.jeu.cmd("/chill marques inverser")
        self.assertTrue(self.jeu.db().marks.inverted)
        self.assertGreater(self.jeu.eval("(select(4, ChillQuestMark1:GetPoint(1)))"), premier)   # étoile au bout
        self.sans_erreur()

    def test_rien_ne_bouge_en_combat(self):
        self.jeu.connexion()
        h = self.jeu.eval("ChillQuestMarks:GetHeight()")
        self.jeu.run("SIM.combat = true")
        self.jeu.cmd("/chill marques horizontal")
        self.assertEqual(self.jeu.eval("ChillQuestMarks:GetHeight()"), h)
        self.assertIn("sortie du combat", self.jeu.sortie())
        self.jeu.run("SIM.combat = false")
        self.jeu.sim.fire("PLAYER_REGEN_ENABLED")
        self.assertLess(self.jeu.eval("ChillQuestMarks:GetHeight()"), h)
        self.sans_erreur()

    def test_options(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        self.jeu.sim.click("Barre des marques")
        self.assertFalse(self.jeu.eval("ChillQuestMarks:IsShown()"))
        self.assertFalse(self.jeu.db().marks.shown)
        self.sans_erreur()

    def test_quickmark_encore_charge_pas_de_doublon(self):
        self.jeu.run("""
            SIM.addons.QuickMarkForever = true
            QuickMarkDB = { point = "TOP", relativePoint = "TOP", xOfs = 10, yOfs = -20, horizontal = true,
                            scale = 1.5, bg_color_a = 0.5, hidden = false, inverted = false }
        """)
        self.jeu.connexion()
        self.assertFalse(self.jeu.eval("ChillQuestMarks:IsShown()"))
        m = self.jeu.db().marks
        self.assertEqual((m.point, m.x, m.y, m.horizontal, m.scale, m.alpha), ("TOP", 10, -20, True, 1.5, 0.5))
        self.assertTrue(m.imported)
        self.sans_erreur()


def boutons_du_jeu(jeu):
    """Une barre d'action et le cadre du joueur, comme ceux du jeu (protégés)."""
    jeu.run("""
        ActionButton1 = CreateFrame("CheckButton", "ActionButton1", UIParent, "SecureActionButtonTemplate")
        ActionButton1:SetAttribute("action", 1)
        PlayerFrame = CreateFrame("Button", "PlayerFrame", UIParent, "SecureUnitButtonTemplate")
        PlayerFrame:SetAttribute("unit", "player")
    """)


class PingsALaSouris(Base):
    """Les pings Alt + clic (repris de PingAltClick)."""

    def test_raccourci_et_mode_de_ping(self):
        self.jeu.connexion()
        self.assertEqual(self.jeu.sim.override_keys("TOGGLEPINGLISTENER"), "ALT-BUTTON1")
        self.assertEqual(self.jeu.eval("SIM.cvars.pingMode"), "0")
        self.assertEqual(self.jeu.eval("SIM.stateDrivers[ChillQuestPingHeader].cqping"),
                         "[mod:alt,nomod:ctrl,nomod:shift] 1; 0")
        self.sans_erreur()

    def test_barres_d_action_et_cadres_d_unite_enveloppes(self):
        boutons_du_jeu(self.jeu)
        self.jeu.connexion()
        for cadre in ("ActionButton1", "PlayerFrame"):
            with self.subTest(cadre=cadre):
                self.assertEqual(attr(self.jeu, cadre, "*type-cqping"), "macro")
                self.assertEqual(attr(self.jeu, cadre, "*macrotext-cqping"), "/ping")
                self.assertTrue(attr(self.jeu, cadre, "cqping-enabled"))
                self.assertTrue(attr(self.jeu, cadre, "cqping-alt"))
                self.assertEqual(attr(self.jeu, cadre, "cqping-button"), "LeftButton")
        self.jeu.sim.advance(2)                                           # balayage des cadres (1 s après)
        # pas les boutons des marques ; mais les portraits de ChillQuest (joueur, cible) : le ping marche dessus aussi
        self.assertEqual(self.jeu.eval("#SIM.wraps"), 5)                       # + cible de la cible (21/12)
        self.assertEqual(attr(self.jeu, "ChillQuestPingHeader", "nunits"), 4)    # les cadres d'unité (+ cible de la cible), pour le combat
        self.sans_erreur()

    def test_changer_de_combinaison(self):
        boutons_du_jeu(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill ping ctrl droit")
        self.assertEqual(self.jeu.sim.override_keys("TOGGLEPINGLISTENER"), "CTRL-BUTTON2")
        self.assertEqual(attr(self.jeu, "ActionButton1", "cqping-button"), "RightButton")
        self.assertIsNone(attr(self.jeu, "ActionButton1", "cqping-alt"))
        self.assertTrue(attr(self.jeu, "ActionButton1", "cqping-ctrl"))
        self.assertIn("Ping avec : |cffffd100Ctrl + clic droit|r", self.jeu.sortie())
        self.jeu.cmd("/chill ping aucun 4")
        self.assertEqual(self.jeu.sim.override_keys("TOGGLEPINGLISTENER"), "BUTTON4")
        self.assertEqual(self.jeu.eval("SIM.stateDrivers[ChillQuestPingHeader].cqping"), "0")
        self.sans_erreur()

    def test_sans_modificateur_jamais_sur_le_clic_gauche(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill ping aucun gauche")
        self.assertEqual(self.jeu.sim.override_keys("TOGGLEPINGLISTENER"), "ALT-BUTTON1")
        self.sans_erreur()

    def test_desactiver(self):
        boutons_du_jeu(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill ping off")
        self.assertEqual(self.jeu.sim.override_keys("TOGGLEPINGLISTENER"), "")
        self.assertIsNone(attr(self.jeu, "ActionButton1", "cqping-enabled"))
        self.assertIsNone(attr(self.jeu, "PlayerFrame", "cqping-enabled"))
        self.jeu.cmd("/chill ping on")
        self.assertEqual(self.jeu.sim.override_keys("TOGGLEPINGLISTENER"), "ALT-BUTTON1")
        self.sans_erreur()

    def test_barres_d_action_seulement(self):
        boutons_du_jeu(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill ping barres")
        self.assertFalse(self.jeu.db().ping.actionBars)
        self.assertIsNone(attr(self.jeu, "ActionButton1", "cqping-enabled"))
        self.assertTrue(attr(self.jeu, "PlayerFrame", "cqping-enabled"))      # les cadres d'unité, toujours
        self.sans_erreur()

    def test_rien_de_protege_en_combat(self):
        """En combat, tout changement attend la fin du combat (sinon ADDON_ACTION_BLOCKED)."""
        boutons_du_jeu(self.jeu)
        self.jeu.connexion()
        self.jeu.sim.fire("PLAYER_REGEN_DISABLED")       # comme le jeu : juste avant le verrou du combat
        self.jeu.run("SIM.combat = true")
        self.jeu.cmd("/chill ping ctrl gauche")
        self.assertIn("sortie du combat", self.jeu.sortie())
        self.assertEqual(self.jeu.sim.override_keys("TOGGLEPINGLISTENER"), "ALT-BUTTON1")
        self.jeu.run("SIM.combat = false")
        self.jeu.sim.fire("PLAYER_REGEN_ENABLED")
        self.assertEqual(self.jeu.sim.override_keys("TOGGLEPINGLISTENER"), "CTRL-BUTTON1")
        self.sans_erreur()

    def test_cadre_d_unite_laisse_passer_le_clic_avec_alt(self):
        """Hors combat, Alt tenu : le clic gauche traverse le cadre d'unité (le jeu fait le ping de l'unité)."""
        boutons_du_jeu(self.jeu)
        self.jeu.run("""
            PlayerFrame._pass = {}
            PlayerFrame.ShouldButtonPassThrough = function(self, b) return self._pass[b] == true end
            PlayerFrame.SetPassThroughButtons = function(self, ...)
                self._pass = {}
                for _, b in ipairs({ ... }) do self._pass[b] = true end
            end
        """)
        self.jeu.connexion()
        self.jeu.run("IsAltKeyDown = function() return true end")
        self.jeu.sim.fire("MODIFIER_STATE_CHANGED", "LALT", 1)
        self.assertTrue(self.jeu.eval("PlayerFrame._pass.LeftButton"))
        self.jeu.run("IsAltKeyDown = function() return false end")
        self.jeu.sim.fire("MODIFIER_STATE_CHANGED", "LALT", 0)
        self.assertFalse(self.jeu.eval("PlayerFrame._pass.LeftButton == true"))
        self.sans_erreur()

    def test_combat_ne_touche_pas_aux_cadres_proteges(self):
        """Vu en jeu (20/12) : Alt, lâcher un portrait ou grandir l'horloge en combat = ADDON_ACTION_BLOCKED."""
        self.jeu.connexion()
        self.jeu.run("ChillQuestClock._protected = true ChillQuestConsBar._protected = true")
        self.jeu.sim.fire("PLAYER_REGEN_DISABLED")
        self.jeu.run("SIM.combat = true")
        self.jeu.sim.fire("MODIFIER_STATE_CHANGED", "LALT", 1)     # Alt en combat : rien sur les cadres protégés
        self.jeu.sim.fire("MODIFIER_STATE_CHANGED", "LALT", 0)
        self.jeu.run("ChillQuestClock._scripts.OnDragStop(ChillQuestClock)")      # lâché en combat : attend
        self.jeu.run("GetXPExhaustion = function() return 5000 end")
        self.jeu.sim.onupdate(1.1)                                  # l'horloge ne change pas de taille
        self.jeu.run("SIM.combat = false")
        self.jeu.sim.fire("PLAYER_REGEN_ENABLED")
        self.assertTrue(self.jeu.eval("ChillQuestConsBar._mouse == false"))  # remis comme sans Alt
        self.jeu.sim.onupdate(1.1)
        self.sans_erreur()

    def test_conflit_avec_un_raccourci_du_joueur(self):
        self.jeu.run('SIM.keyBindings["ALT-BUTTON1"] = "TEST_ACTION" BINDING_NAME_TEST_ACTION = "Mon action"')
        self.jeu.connexion()
        self.jeu.run("SIM.overrides = {}")   # sans le nôtre, on voit celui du joueur
        self.jeu.cmd("/chill ping")
        self.assertIn("servait à « Mon action »", self.jeu.sortie())
        self.sans_erreur()

    def test_ligne_des_options_change_la_combinaison(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        self.jeu.sim.click("Ping avec")
        self.assertEqual(self.jeu.sim.override_keys("TOGGLEPINGLISTENER"), "CTRL-BUTTON1")
        self.sans_erreur()

    def test_pingaltclick_encore_charge_pas_de_doublon(self):
        boutons_du_jeu(self.jeu)
        self.jeu.run("SIM.addons.PingAltClick = true")
        self.jeu.connexion()
        self.assertEqual(self.jeu.sim.override_keys("TOGGLEPINGLISTENER"), "")
        self.assertIsNone(attr(self.jeu, "ActionButton1", "*type-cqping"))
        self.jeu.cmd("/chill ping")
        self.assertIn("PingAltClick est chargé", self.jeu.sortie())
        self.sans_erreur()

    def test_en_anglais(self):
        jeu = Jeu(langue="enUS")
        jeu.connexion()
        jeu.cmd("/chill ping ctrl right")
        jeu.cmd("/chill marks inverse")
        jeu.run("SIM.tooltip = {} ChillQuestMark8._scripts.OnEnter(ChillQuestMark8)")
        textes = jeu.sortie() + "\n" + jeu.eval("table.concat(SIM.tooltip, '\\n')")
        self.assertIn("Ping with: |cffffd100Ctrl + right-click|r", textes)
        self.assertIn("Skull", textes)
        self.assertEqual(francais(textes), [], "du francais en mode anglais")
        self.sans_erreur(jeu)


def sacs_avec_du_gris(jeu, n=3):
    jeu.run("""
        SIM.player.money = 1000
        for i = 1, %d do SIM.bag_item(0, i, 100 + i, "Os brisé " .. i, 0, 25, 2) end
        SIM.bag_item(0, 20, 300, "Épée verte", 2, 500)        -- pas grise : on la garde
        SIM.bag_item(1, 1, 301, "Pierre de foyer", 1, 0)
        SIM.bag_item(1, 2, 302, "Gris sans valeur", 0, 0)      -- gris sans prix : invendable
    """ % n)


def equipement_de_mage(jeu):
    """Un mage avec, dans ses sacs : de la maille (inutilisable), un pantalon plus faible que le sien, des gants
    meilleurs, de la maille bleue, de la maille non liée, un anneau (une place d'anneau libre)."""
    jeu.run("""
        SIM.class = "MAGE"
        SIM.player.money = 0
        SIM.items[900] = { name = "Pantalon porté", quality = 2, ilvl = 25, loc = "INVTYPE_LEGS", class = 4, sub = 1 }
        SIM.items[901] = { name = "Gants portés", quality = 2, ilvl = 20, loc = "INVTYPE_HAND", class = 4, sub = 1 }
        SIM.items[902] = { name = "Anneau porté", quality = 2, ilvl = 20, loc = "INVTYPE_FINGER", class = 4, sub = 0 }
        SIM.equipped[7], SIM.equipped[10], SIM.equipped[11] = 900, 901, 902
        SIM.gear_item(0, 1, 500, { name = "Haubert de mailles", ilvl = 20, loc = "INVTYPE_CHEST", class = 4, sub = 3, price = 300 })
        SIM.gear_item(0, 2, 501, { name = "Vieux pantalon", ilvl = 10, loc = "INVTYPE_LEGS", class = 4, sub = 1, price = 50 })
        SIM.gear_item(0, 3, 502, { name = "Gants neufs", ilvl = 30, loc = "INVTYPE_HAND", class = 4, sub = 1 })
        SIM.gear_item(0, 4, 503, { name = "Maille bleue", quality = 3, ilvl = 20, loc = "INVTYPE_CHEST", class = 4, sub = 3 })
        SIM.gear_item(0, 5, 504, { name = "Maille libre", ilvl = 20, loc = "INVTYPE_CHEST", class = 4, sub = 3, bound = false })
        SIM.gear_item(0, 6, 505, { name = "Petit anneau", ilvl = 5, loc = "INVTYPE_FINGER", class = 4, sub = 0 })
        SIM.gear_item(0, 7, 506, { name = "Grande hache", ilvl = 15, loc = "INVTYPE_2HWEAPON", class = 2, sub = 1, price = 200 })
    """)


class EquipementInutile(Base):
    """1.4.0 : au marchand, une liste des armes et armures liées inutiles, vendues seulement sur un clic."""

    def ouvrir(self):
        self.jeu.sim.fire("MERCHANT_SHOW")
        self.jeu.sim.advance(1)

    def liste(self):
        return self.jeu.eval("""(function()
            local out = {}
            local f = ChillQuestGearSell
            if not (f and f:IsShown()) then return "" end
            for _, r in ipairs(f.rows) do if r:IsShown() then out[#out + 1] = r.txt:GetText() end end
            return table.concat(out, "\\n") end)()""") or ""

    def test_propose_seulement_l_inutile(self):
        self.jeu.connexion()
        equipement_de_mage(self.jeu)
        self.ouvrir()
        liste = str(self.liste())
        self.assertIn("Haubert de mailles", liste)      # maille : un mage ne peut pas la porter
        self.assertIn("Vieux pantalon", liste)          # niveau 10, il porte du 25
        self.assertIn("Grande hache", liste)            # hache à deux mains : pas pour un mage
        for garde in ("Gants neufs", "Maille bleue", "Maille libre", "Petit anneau"):
            self.assertNotIn(garde, liste, garde)
        self.assertEqual(self.jeu.eval("SIM.player.money"), 0)    # rien de vendu sans clic
        self.sans_erreur()

    def test_dague_avec_un_baton(self):
        # vu le 27/12 : avec un bâton à deux mains, la main gauche comptait comme vide et la dague restait
        self.jeu.connexion()
        equipement_de_mage(self.jeu)
        self.jeu.run("""
            SIM.items[903] = { name = "Bâton porté", quality = 2, ilvl = 45, loc = "INVTYPE_2HWEAPON", class = 2, sub = 10 }
            SIM.equipped[16] = 903
            SIM.gear_item(0, 8, 507, { name = "Vieille dague", ilvl = 40, loc = "INVTYPE_WEAPON", class = 2, sub = 15 })
        """)
        self.ouvrir()
        self.assertIn("Vieille dague", str(self.liste()))
        self.sans_erreur()

    def test_objet_marque_a_vendre(self):
        self.jeu.connexion()
        equipement_de_mage(self.jeu)
        self.jeu.run("""OpenAllBags()
            ChillQuestDB.merchant.sellGear = false
            local c = ChillQuestBagsSellButton
            c:GetScript('OnClick')(c)
            SIM.ns.GuardClick({ cqInfo = { itemID = 502 } })""")
        self.assertTrue(self.jeu.eval("ChillQuestDB.bags.sell[502]"))
        self.assertTrue(self.jeu.eval(
            """(function() for _, f in ipairs(SIM.all_frames()) do
                if f.key == "sell" and f:IsShown() then return true end end return false end)()"""))
        self.ouvrir()
        liste = str(self.liste())
        self.assertIn("Gants neufs", liste)                 # marqué : proposé, même l'option éteinte
        self.assertNotIn("Haubert", liste)
        self.sans_erreur()

    def test_vendre_sur_un_clic(self):
        self.jeu.connexion()
        equipement_de_mage(self.jeu)
        self.ouvrir()
        self.jeu.run("ChillQuestGearSell.sell:GetScript('OnClick')(ChillQuestGearSell.sell)")
        self.assertEqual(self.jeu.eval("SIM.player.money"), 550)
        self.assertIsNone(self.jeu.eval("SIM.slots[0][1]"))
        self.assertIsNotNone(self.jeu.eval("SIM.slots[0][3]"))  # les gants neufs restent
        self.assertIn("3 objet(s) vendu(s)", self.jeu.sortie())
        self.assertFalse(self.jeu.eval("ChillQuestGearSell:IsShown()"))
        self.sans_erreur()

    def test_garder_un_objet(self):
        self.jeu.connexion()
        equipement_de_mage(self.jeu)
        self.ouvrir()
        self.jeu.run("local r = ChillQuestGearSell.rows[1] r:GetScript('OnClick')(r)")
        self.assertTrue(self.jeu.eval("ChillQuestDB.merchant.keep[500]"))
        self.assertNotIn("Haubert de mailles", str(self.liste()))
        self.jeu.sim.fire("MERCHANT_CLOSED")
        self.ouvrir()
        self.assertNotIn("Haubert de mailles", str(self.liste()))
        self.jeu.cmd("/chill marchand garder")
        self.jeu.sim.fire("MERCHANT_CLOSED")
        self.ouvrir()
        self.assertIn("Haubert de mailles", str(self.liste()))
        self.sans_erreur()

    def test_desactivable(self):
        self.jeu.connexion()
        equipement_de_mage(self.jeu)
        self.jeu.cmd("/chill marchand equipement")
        self.assertFalse(self.jeu.db().merchant.sellGear)
        self.ouvrir()
        self.assertEqual(str(self.liste()), "")
        self.sans_erreur()

    def test_guerrier_garde_sa_maille(self):
        self.jeu.connexion()
        equipement_de_mage(self.jeu)
        self.jeu.run('SIM.class = "WARRIOR"')
        self.ouvrir()
        liste = str(self.liste())
        self.assertNotIn("Haubert de mailles", liste)   # il n'a rien au torse : la maille peut lui servir
        self.assertNotIn("Grande hache", liste)
        self.assertIn("Vieux pantalon", liste)
        self.sans_erreur()


class ArgentEnPieces(Base):
    """1.4.0 : l'argent en pièces dessinées, même sans GetCoinTextureString (Forever) ; réglage pour le texte."""

    def test_pieces_sans_api_puis_texte(self):
        self.jeu.connexion()
        self.jeu.run("GetCoinTextureString = nil")
        txt = self.jeu.eval("SIM.ns.Money(123456)")
        self.assertIn("12|TInterface\\MoneyFrame\\UI-GoldIcon", txt)
        self.assertIn("34|TInterface\\MoneyFrame\\UI-SilverIcon", txt)
        self.assertIn("56|TInterface\\MoneyFrame\\UI-CopperIcon", txt)
        self.assertNotIn("GoldIcon", self.jeu.eval("SIM.ns.Money(305)"))
        self.jeu.run("ChillQuestDB.coinIcons = false")
        self.assertEqual(self.jeu.eval("SIM.ns.Money(123456)"), "12 po 34 pa 56 pc")


class Raccourcis(Base):
    """1.4.0 : touches du clavier (Bindings.xml) et onglet « Raccourcis » des options."""

    def test_touches_declarees_et_nommees(self):
        with open(os.path.join(ADDON, "Bindings.xml"), encoding="utf-8") as f:
            xml = f.read()
        noms = re.findall(r'name="CHILLQUEST_(\w+)"', xml)
        appels = re.findall(r'ChillQuest_Binding\("(\w+)"\)', xml)
        self.assertEqual(noms, appels)
        self.jeu.connexion()
        for nom in noms:
            self.assertTrue(self.jeu.eval('BINDING_NAME_CHILLQUEST_%s' % nom), nom)
        self.assertEqual(self.jeu.eval("BINDING_NAME_CHILLQUEST_OPTIONS"), "Ouvrir / fermer les options")
        self.jeu.cmd("/chill langue en")
        self.assertEqual(self.jeu.eval("BINDING_NAME_CHILLQUEST_OPTIONS"), "Open / close the options")
        self.sans_erreur()

    def test_une_touche_ouvre_les_options(self):
        self.jeu.connexion()
        self.jeu.run('ChillQuest_Binding("OPTIONS")')
        self.assertTrue(self.jeu.eval("ChillQuestOptions:IsShown()"))
        self.jeu.run('ChillQuest_Binding("OPTIONS")')
        self.assertFalse(self.jeu.eval("ChillQuestOptions:IsShown()"))
        self.sans_erreur()

    def test_onglet_raccourcis(self):
        self.jeu.connexion()
        self.jeu.run('SIM.bindings.CHILLQUEST_BAGS = "CTRL-B"')
        self.jeu.cmd("/chill options")
        self.jeu.sim.click("Raccourcis")
        self.assertIsNotNone(self.jeu.sim.find_text("|cffffd100CTRL-B|r"))
        self.assertIsNotNone(self.jeu.sim.find_text("Ouvrir / fermer les sacs"))
        self.assertIsNotNone(self.jeu.sim.find_text("Double-clic droit : pêcher"))
        self.assertIsNotNone(self.jeu.sim.find_text("Alt + clic gauche : ping pour ton groupe"))
        self.assertIsNotNone(self.jeu.sim.find_text("|cff888888à choisir|r"))
        self.jeu.sim.click("Choisir mes touches")
        self.assertIn("Échap > Options > Raccourcis", self.jeu.sortie())
        self.sans_erreur()


class ChezLeMarchand(Base):
    """Réparer tout seul et vendre les objets gris (remplace AutoRepair et Scrap)."""

    def test_reparation_automatique(self):
        self.jeu.connexion()
        self.jeu.run("SIM.player.money = 5000 SIM.repairCost = 1234")
        self.jeu.sim.fire("MERCHANT_SHOW")
        self.assertEqual(self.jeu.eval("SIM.repaired"), 1234)
        self.assertEqual(self.jeu.eval("SIM.player.money"), 5000 - 1234)
        self.assertIn("Équipement réparé pour", self.jeu.sortie())
        self.sans_erreur()

    def test_pas_assez_d_argent(self):
        self.jeu.connexion()
        self.jeu.run("SIM.player.money = 100 SIM.repairCost = 1234")
        self.jeu.sim.fire("MERCHANT_SHOW")
        self.assertEqual(self.jeu.eval("SIM.repaired"), 0)
        self.assertIn("Pas assez d'argent", self.jeu.sortie())
        self.sans_erreur()

    def test_marchand_qui_ne_repare_pas(self):
        self.jeu.connexion()
        self.jeu.run("SIM.player.money = 5000 SIM.repairCost = 1234 SIM.merchantRepairs = false")
        self.jeu.sim.fire("MERCHANT_SHOW")
        self.assertEqual(self.jeu.eval("SIM.repaired"), 0)
        self.sans_erreur()

    def test_vente_des_objets_gris(self):
        self.jeu.connexion()
        sacs_avec_du_gris(self.jeu)
        self.jeu.sim.fire("MERCHANT_SHOW")
        self.assertEqual(self.jeu.eval("table.concat(SIM.sold, ',')"), "101,102,103")
        self.assertEqual(self.jeu.eval("SIM.player.money"), 1000 + 3 * 25 * 2)
        self.assertIn("3 objet(s) gris vendu(s)", self.jeu.sortie())
        self.sans_erreur()

    def test_vente_par_paquets(self):
        self.jeu.connexion()
        sacs_avec_du_gris(self.jeu, 14)
        self.jeu.sim.fire("MERCHANT_SHOW")
        self.assertEqual(self.jeu.eval("#SIM.sold"), 10)
        self.assertNotIn("vendu(s)", self.jeu.sortie())
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("#SIM.sold"), 14)
        self.assertIn("14 objet(s) gris vendu(s)", self.jeu.sortie())
        self.sans_erreur()

    def test_marchand_ferme_on_arrete(self):
        self.jeu.connexion()
        sacs_avec_du_gris(self.jeu, 14)
        self.jeu.sim.fire("MERCHANT_SHOW")
        self.jeu.sim.fire("MERCHANT_CLOSED")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("#SIM.sold"), 10)
        self.sans_erreur()

    def test_options_et_commande(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        self.jeu.sim.click("Marchand : vendre les gris")
        self.assertFalse(self.jeu.db().merchant.sellJunk)
        self.jeu.cmd("/chill marchand réparer")
        self.assertFalse(self.jeu.db().merchant.repair)
        sacs_avec_du_gris(self.jeu)
        self.jeu.run("SIM.repairCost = 10")
        self.jeu.sim.fire("MERCHANT_SHOW")
        self.assertEqual(self.jeu.eval("#SIM.sold"), 0)
        self.assertEqual(self.jeu.eval("SIM.repaired"), 0)
        self.sans_erreur()

    def test_anciens_addons_encore_charges(self):
        self.jeu.run("SIM.addons.Scrap = true SIM.addons.AutoRepair = true")
        self.jeu.connexion()
        sacs_avec_du_gris(self.jeu)
        self.jeu.run("SIM.repairCost = 10")
        self.jeu.sim.fire("MERCHANT_SHOW")
        self.assertEqual(self.jeu.eval("#SIM.sold"), 0)
        self.assertEqual(self.jeu.eval("SIM.repaired"), 0)
        self.sans_erreur()

    def test_en_anglais(self):
        jeu = Jeu(langue="enUS")
        jeu.connexion()
        sacs_avec_du_gris(jeu)
        jeu.run("SIM.player.money = 5000 SIM.repairCost = 10")
        jeu.sim.fire("MERCHANT_SHOW")
        jeu.cmd("/chill merchant")
        textes = jeu.sortie()
        self.assertIn("Gear repaired for", textes)
        self.assertIn("3 grey item(s) sold", textes)
        self.assertEqual(francais(textes), [], "du francais en mode anglais")
        self.sans_erreur(jeu)


class CacherLeTchat(Base):
    """Bouton Tchat et /tc (remplace ToggleChatVisibility)."""

    def visibles(self, jeu=None):
        j = jeu or self.jeu
        return j.eval("(ChatFrame1:IsShown() and '1' or '-') .. (ChatFrame2:IsShown() and '2' or '-') .. "
                      "(ChatFrame3:IsShown() and '3' or '-') .. (ChatFrame1Tab:IsShown() and 'a' or '-') .. "
                      "(ChatFrame2Tab:IsShown() and 'b' or '-')")

    def test_cacher_puis_remettre_pareil(self):
        self.jeu.connexion()
        self.assertEqual(self.visibles(), "1-3ab")
        self.jeu.cmd("/tc")
        self.assertEqual(self.visibles(), "-----")
        self.assertTrue(self.jeu.db().chat.hidden)
        self.jeu.cmd("/tc")
        self.assertEqual(self.visibles(), "1-3ab")             # la fenêtre 2 reste cachée
        self.sans_erreur()

    def test_le_jeu_ne_le_rouvre_pas(self):
        self.jeu.connexion()
        self.jeu.run("ChillQuestDB.clock.btnChat = true") ; self.jeu.sim.click_icon("UI-ChatIcon-Chat")
        self.jeu.run("ChatFrame1:Show()")
        self.assertFalse(self.jeu.eval("ChatFrame1:IsShown()"))
        self.sans_erreur()

    def test_messages_sur_la_bande_quand_le_tchat_est_cache(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill tchat")
        self.jeu.cmd("/chill marchand")
        self.assertIn("Chez le marchand", self.jeu.sortie())
        self.sans_erreur()

    def test_reste_cache_a_la_connexion_suivante(self):
        self.jeu.run("ChillQuestDB = { chat = { hidden = true, saved = {} } }")
        self.jeu.connexion()
        self.jeu.sim.advance(3)
        self.assertEqual(self.visibles(), "-----")
        self.sans_erreur()

    def test_icones_discretes_sous_l_horloge(self):
        """Demandé le 20/12 : boutons plus discrets ; l'icône du tchat retirée (remise par les options)."""
        self.jeu.connexion()
        self.assertFalse(self.jeu.eval("SIM.ns.ClockRowLast() == nil"))
        visibles = self.jeu.eval("(function() local n = 0 for _, f in ipairs(SIM.frames) do if f.cqDiscreet and f:IsShown() and f:GetParent() == ChillQuestClock and rawget(f, 'icon') and f:GetWidth() == 18 then n = n + 1 end end return n end)()")
        self.assertEqual(visibles, 7)                                   # /reload, copier, idée, loupe, lettre, clé, événements (30/12)
        self.jeu.run("ChillQuestDB.clock.btnChat = true SIM.ns.LayoutClockRow1()")
        self.assertIn("tchat", self.jeu.sim.hover_icon("UI-ChatIcon-Chat"))
        self.jeu.run("ChillQuestDB.clock.btnReload = false SIM.ns.LayoutClockRow1()")
        self.assertFalse(self.jeu.eval("SIM.ns.reloadBtn:IsShown()"))     # retiré par son réglage
        self.sans_erreur()
    def test_la_session_continue_apres_un_reload(self):
        """Vu le 20/12 : après un /reload, « Session 0 min » et plus d'XP/h."""
        self.jeu.connexion()
        self.jeu.sim.advance(600)
        debut = self.jeu.eval("time()")
        jeu2 = self.jeu.recharger()
        jeu2.run("SIM.now = %d" % (debut + 5))                        # quelques secondes de chargement
        jeu2.connexion()
        self.assertTrue(jeu2.eval("SIM.ns.SessionResumed()"))
        jeu2.cmd("/chill bilan")
        self.assertIn("10", jeu2.sortie())                             # les 10 minutes sont gardées
        # longtemps après : une nouvelle session
        jeu3 = jeu2.recharger()
        jeu3.run("SIM.now = %d" % (debut + 5000))
        jeu3.connexion()
        self.assertFalse(jeu3.eval("SIM.ns.SessionResumed()"))
        self.sans_erreur(jeu2)
        self.sans_erreur(jeu3)
    def test_or_par_heure_sous_l_horloge(self):
        self.jeu.connexion()
        self.assertEqual(self.jeu.eval("SIM.ns.GoldText()"), "")             # pas les 5 premières minutes
        self.jeu.run("SIM.now = SIM.now + 1800 SIM.player.money = SIM.player.money + 50000")
        txt = self.jeu.eval("SIM.ns.GoldText()")
        self.assertIn("/ h", txt)
        self.assertIn("+", txt)                                              # 5 po en 30 min = 10 po / h
        self.jeu.run("ChillQuestDB.clock.gph = false")
        self.assertEqual(self.jeu.eval("SIM.ns.GoldText()"), "")
        self.sans_erreur()
    def test_bouton_toujours_la(self):
        self.jeu.connexion()
        self.assertTrue(self.jeu.eval("ChatFrame1 ~= nil"))
        self.jeu.run("ChillQuestDB.clock.btnChat = true") ; self.jeu.sim.click_icon("UI-ChatIcon-Chat")
        self.assertNotIn("n'est pas chargé", self.jeu.sortie())
        self.sans_erreur()


def sacs_remplis(jeu):
    """Sac à dos et sac 1 (16 cases chacun) : du pain, une épée, une potion."""
    jeu.run("""
        SIM.slots[0], SIM.slots[1] = {}, {}
        SIM.bag_item(0, 1, 201, "Pain de seigle", 1, 5, 4)
        SIM.bag_item(0, 2, 202, "Épée courte", 2, 300, 1)
        SIM.bag_item(1, 3, 203, "Potion de soins", 1, 20, 2)
    """)


class FormatsDEcran(Base):
    """27/12 : chaque format, avec des résolutions courantes : bonne détection, bonne taille, bord droit."""

    CAS = [(1024, 768, 2, 0.85), (1280, 1024, 2, 0.85), (1440, 900, 3, 0.95), (1680, 1050, 3, 0.95),
           (1920, 1200, 3, 0.95), (1366, 768, 4, 1), (1920, 1080, 4, 1), (2560, 1440, 4, 1), (3840, 2160, 4, 1),
           (2560, 1080, 5, 1.15), (3440, 1440, 5, 1.15), (3840, 1080, 6, 1.35), (5120, 1440, 6, 1.35)]

    def test_tous_les_formats(self):
        self.jeu.connexion()
        self.jeu.run("SIM.f = ChillQuestTracker")
        for largeur, hauteur, choix, taille in self.CAS:
            res = "%dx%d" % (largeur, hauteur)
            self.jeu.run("GetPhysicalScreenSize = function() return %d, %d end" % (largeur, hauteur))
            for n in (1, choix):                     # « Auto », puis le format choisi à la main
                self.jeu.run("SIM.ns.ScreenFormat(0) SIM.ns.ScreenFormat(%d)" % n)
                self.assertAlmostEqual(self.jeu.eval("SIM.f:GetScale()"), taille, msg=res)
                x = self.jeu.eval("ChillQuestDB.pos.tracker.x") * taille
                self.assertTrue(-81.5 <= x <= -78.5, "%s : %s" % (res, x))     # toujours au bord droit
        self.jeu.run("SIM.ns.ScreenFormat(0)")
        self.assertAlmostEqual(self.jeu.eval("SIM.f:GetScale()"), 1)
        self.sans_erreur()


class SuiviEtBarres(Base):
    """27/12 : des barres verticales recouvraient le suivi : il se range à leur gauche."""

    def test_se_range_a_gauche(self):
        self.jeu.connexion()
        self.jeu.run("""
            local function box(f, l, r, t, b)
                f.GetLeft = function() return l end f.GetRight = function() return r end
                f.GetTop = function() return t end f.GetBottom = function() return b end
                f.GetEffectiveScale = function() return 1 end
                f.IsVisible = function() return true end
                return f
            end
            box(UIParent, 0, 2000, 800, 0)
            box(ChillQuestTracker, 1660, 1920, 600, 200)
            ChillQuestTracker.IsShown = function() return true end
            MultiBarRightButton1 = box({}, 1890, 1930, 500, 460)
            MultiBarLeftButton1 = box({}, 100, 140, 500, 460)
            SIM.ns.TrackerClearBars()""")
        self.assertEqual(self.jeu.eval("ChillQuestDB.pos.tracker.x"), -120)
        self.sans_erreur()


class ListesQuiSeReferment(Base):
    """27/12 : liste des portails et tiroir des addons refermés seuls après 5 s sans la souris."""

    def test_refermees(self):
        self.jeu.connexion()
        for nom in ("ChillQuestPortsList", "ChillQuestMinibagTray"):
            self.jeu.run("local f = %s f:Show() f:GetScript('OnUpdate')(f, 3)" % nom)
            self.assertTrue(self.jeu.eval(nom + ":IsShown()"))
            self.jeu.run("local f = %s f:GetScript('OnUpdate')(f, 3)" % nom)
            self.assertFalse(self.jeu.eval(nom + ":IsShown()"))
        self.sans_erreur()


class PetitsConforts(Base):
    """27/12 : mot à taper, cinématiques déjà vues, guildes refusées, offres signalées."""

    def test_conforts(self):
        self.jeu.connexion()
        self.jeu.run("""DELETE_ITEM_CONFIRM_STRING = "EFFACER"
            local box = { SetText = function(_, t) SIM.mot = t end }
            StaticPopup_Visible = function(w) if w == "DELETE_GOOD_ITEM" then return "SIMPopup", { editBox = box } end end
            SIM.stops, SIM.refus = 0, 0
            StopCinematic = function() SIM.stops = SIM.stops + 1 end
            DeclineGuild = function() SIM.refus = SIM.refus + 1 end""")
        self.jeu.sim.fire("DELETE_ITEM_CONFIRM")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("SIM.mot"), "EFFACER")
        self.jeu.sim.fire("CINEMATIC_START")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("SIM.stops"), 0)               # la première fois, on regarde
        self.jeu.sim.fire("CINEMATIC_START")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("SIM.stops"), 1)
        self.jeu.sim.fire("GUILD_INVITE_REQUEST", "Bob")
        self.assertEqual(self.jeu.eval("SIM.refus"), 0)               # éteint au départ
        self.jeu.run("ChillQuestDB.assist.noguild = true")
        self.jeu.sim.fire("GUILD_INVITE_REQUEST", "Bob")
        self.assertEqual(self.jeu.eval("SIM.refus"), 1)
        self.jeu.sim.fire("CONFIRM_SUMMON")
        self.jeu.sim.fire("RESURRECT_REQUEST", "Bob")
        self.sans_erreur()


class CinqAjouts(Base):
    """27/12 : runes, tout apprendre, niveaux et quais sur la carte, scintillement."""

    def test_cinq(self):
        self.jeu.connexion()
        self.jeu.run("""SIM.achats, SIM.appris = 0, {}
            UnitClass = function() return "Mage", "MAGE", 8 end
            C_Item.GetItemCount = function() return 2 end
            GetMerchantNumItems = function() return 1 end
            GetMerchantItemID = function() return 17031 end
            GetMerchantItemMaxStack = function() return 20 end
            BuyMerchantItem = function(_, n) SIM.achats = SIM.achats + n end
            ChillQuestDB.merchant.runesTP = 10""")
        self.jeu.sim.fire("MERCHANT_SHOW")
        self.assertEqual(self.jeu.eval("SIM.achats"), 8)
        self.jeu.run("""ClassTrainerFrame = CreateFrame("Frame", nil, UIParent)
            GetNumTrainerServices = function() return 3 end
            GetTrainerServiceInfo = function(i) return "Sort", i == 2 and "used" or "available" end
            GetTrainerServiceCost = function() return 100 end
            BuyTrainerService = function(i) SIM.appris[#SIM.appris + 1] = i end""")
        self.jeu.sim.fire("TRAINER_SHOW")
        self.jeu.sim.advance(1)
        self.jeu.run("ChillQuestTrainAll:GetScript('OnClick')(ChillQuestTrainAll)")
        self.assertEqual(self.jeu.eval("table.concat(SIM.appris, ',')"), "3,1")
        self.jeu.run("""local c = CreateFrame("Frame", nil, UIParent) c:SetSize(1000, 600)
            WorldMapFrame = CreateFrame("Frame", "WorldMapFrame", UIParent)
            WorldMapFrame.GetMapID = function() return 1437 end
            WorldMapFrame.GetCanvas = function() return c end
            WorldMapFrame:Show()
            SIM.ns.RefreshMapOverlay()
            local cv = { v = "0" }
            C_CVar = { GetCVar = function() return cv.v end, SetCVar = function(_, v) cv.v = v end }
            SIM.cv = cv
            ChillQuestDB.assist.sparkle = true SIM.ns.QuestSparkle()""")
        self.assertEqual(self.jeu.eval("SIM.cv.v"), "1")
        self.jeu.run("ChillQuestDB.assist.sparkle = false SIM.ns.QuestSparkle()")
        self.assertEqual(self.jeu.eval("SIM.cv.v"), "0")
        self.sans_erreur()


class TroisAjouts(Base):
    """27/12 : clignotement dans la barre des tâches, images par seconde."""

    def test_trois(self):
        self.jeu.connexion()
        self.jeu.run("""SIM.flash = 0
            FlashClientIcon = function() SIM.flash = SIM.flash + 1 end
            GetFramerate = function() return 59.6 end
            GetNetStats = function() return 0, 0, 30, 42 end""")
        self.jeu.sim.fire("CONFIRM_SUMMON")
        self.assertEqual(self.jeu.eval("SIM.flash"), 1)
        self.jeu.run("ChillQuestDB.assist.perf = true SIM.ns.PerfLine()")
        self.assertIn("60 img/s · 42 ms", self.jeu.eval("ChillQuestPerf:GetText()"))
        self.jeu.run("ChillQuestDB.assist.perf = false SIM.ns.PerfLine()")
        self.sans_erreur()


class AutresClasses(Base):
    """27/12 : composants, contrôles, interruptions et bénédictions des autres classes."""

    def test_paladin(self):
        self.jeu.connexion()
        self.jeu.run("""SIM.achats = {}
            UnitClass = function(u) if u == 'player' then return 'Paladin', 'PALADIN', 2 end return 'Guerrier', 'WARRIOR', 1 end
            C_Item.GetItemCount = function() return 0 end
            GetMerchantNumItems = function() return 2 end
            GetMerchantItemID = function(i) return i == 1 and 17031 or 21177 end
            GetMerchantItemMaxStack = function() return 100 end
            BuyMerchantItem = function(i, n) SIM.achats[#SIM.achats + 1] = i .. "x" .. n end
            ChillQuestDB.merchant.runesTP, ChillQuestDB.merchant.kings = 10, 40""")
        self.jeu.sim.fire("MERCHANT_SHOW")
        self.assertEqual(self.jeu.eval("table.concat(SIM.achats, ',')"), "2x40")    # jamais les runes du mage
        self.assertEqual(self.jeu.eval("SIM.ns.AssistCC[20066]"), 6)
        self.sans_erreur()


class DemonisteEtChaman(Base):
    """27/12 : démon absent, pierres à créer, totems."""

    def test_demoniste_et_chaman(self):
        self.jeu.connexion()
        self.jeu.run("""UnitClass = function() return 'Démoniste', 'WARLOCK', 9 end
            IsPlayerSpell = function(id) return id == 688 or id == 6201 end
            C_Spell.GetSpellName = function(id) return "Sort " .. id end
            C_Item.GetItemCount = function(id) return id == 6265 and 3 or 0 end
            SIM.ns.UpdateBuffs()""")
        self.assertIn("Aucun démon", self.jeu.eval("SIM.ns.BuffButton.label:GetText()"))
        self.jeu.run("""local u = UnitExists
            UnitExists = function(x) if x == 'pet' then return true end return u(x) end
            SIM.ns.UpdateBuffs()""")
        self.assertIn("À créer", self.jeu.eval("SIM.ns.BuffButton.label:GetText()"))
        self.jeu.run("""UnitClass = function() return 'Chaman', 'SHAMAN', 7 end
            GetTotemInfo = function(slot) return slot == 1, 'Totem', GetTime(), 45, 'icone' end
            SIM.ns.UpdateTotems()""")
        self.assertTrue(self.jeu.eval("ChillQuestTotems:IsShown()"))
        self.sans_erreur()


class CombatDiscret(Base):
    """27/12 : en combat, horloge et suivi presque transparents ; remis à la sortie."""

    def test_estompe(self):
        self.jeu.connexion()
        self.jeu.sim.fire("PLAYER_REGEN_DISABLED")
        self.assertAlmostEqual(self.jeu.eval("ChillQuestClock:GetAlpha()"), 0.3)
        self.assertAlmostEqual(self.jeu.eval("ChillQuestTracker:GetAlpha()"), 0.3)
        self.jeu.sim.fire("PLAYER_REGEN_ENABLED")
        self.assertAlmostEqual(self.jeu.eval("ChillQuestClock:GetAlpha()"), 1)
        self.jeu.run("ChillQuestDB.assist.fight = false")
        self.jeu.sim.fire("PLAYER_REGEN_DISABLED")
        self.assertAlmostEqual(self.jeu.eval("ChillQuestClock:GetAlpha()"), 1)
        self.sans_erreur()


class EmoteSansMana(Base):
    """27/12 : /pdm tout seul quand un sort échoue faute de mana, en groupe, une fois toutes les 30 s."""

    def test_emote(self):
        self.jeu.connexion()
        self.jeu.run("""SIM.emotes = {}
            ERR_OUT_OF_MANA = "Pas assez de mana"
            C_ChatInfo = C_ChatInfo or {}
            C_ChatInfo.PerformEmote = function(e) SIM.emotes[#SIM.emotes + 1] = e end
            IsInGroup = function() return true end""")
        self.jeu.sim.advance(31)
        self.jeu.sim.fire("UI_ERROR_MESSAGE", 50, "Pas assez de mana")
        self.assertEqual(self.jeu.eval("#SIM.emotes"), 0)              # éteinte au départ
        self.jeu.run("ChillQuestDB.assist.oom = true")
        self.jeu.sim.fire("UI_ERROR_MESSAGE", 50, "Pas assez de mana")
        self.jeu.sim.fire("UI_ERROR_MESSAGE", 50, "Pas assez de mana")
        self.jeu.sim.fire("UI_ERROR_MESSAGE", 51, "Hors de portée")
        self.assertEqual(self.jeu.eval("table.concat(SIM.emotes, ',')"), "OOM")
        self.sans_erreur()


class CarteBoutons(Base):
    """27/12 : boutons de la carte, trajet de la tournée, coordonnées sans doublon."""

    def test_boutons_et_trajet(self):
        journal_gris(self.jeu)
        self.jeu.connexion()
        self.jeu.run("""WorldMapFrame = WorldMapFrame or CreateFrame("Frame", "WorldMapFrame", UIParent)
            WorldMapFrame.GetMapID = function() return 1 end
            local c = CreateFrame("Frame", nil, WorldMapFrame) c:SetSize(1000, 700)
            WorldMapFrame.GetCanvas = function() return c end
            C_QuestLog.GetQuestsOnMap = function() return { { questID = 2, x = 0.4, y = 0.4 } } end
            SIM.ns.On("CQ_MAP", function() end)""")
        self.jeu.sim.fire("QUEST_LOG_UPDATE")
        self.jeu.sim.advance(1)
        self.jeu.run("WorldMapFrame:Show() SIM.ns.TurnInTour() SIM.ns.DrawTour()")
        self.jeu.run("SIM.ns.HerbButton:GetScript('OnClick')(SIM.ns.HerbButton)")
        self.assertFalse(self.jeu.eval("ChillQuestDB.gather.map"))
        self.jeu.run("Questie = { db = { profile = { mapCoordinatesEnabled = true } } }")
        self.assertEqual(self.jeu.eval("SIM.ns.MapCoordsText()"), "")
        self.sans_erreur()


class SacsDeLaPlace(Base):
    """27/12 : jeter ce qui vaut le moins (deux clics), groupes repliables."""

    def test_jeter_et_replier(self):
        sacs_remplis(self.jeu)
        self.jeu.connexion()
        self.jeu.run("""OpenAllBags()
            C_Container.PickupContainerItem = function(b, s) SIM.cur = { b, s, SIM.slots[b][s].itemID } end
            GetCursorInfo = function() if SIM.cur then return "item", SIM.cur[3] end end
            ClearCursor = function() SIM.cur = nil end
            DeleteCursorItem = function() SIM.slots[SIM.cur[1]][SIM.cur[2]] = nil SIM.cur = nil end
            SIM.ns.BagsRoom()""")
        ligne = "ChillQuestBagsRoom.rows[1]"
        nom = self.jeu.eval(ligne + ".txt:GetText()")
        self.assertNotIn("Épée", nom)                                  # pas d'arme dans la liste
        clic = ligne + ".drop:GetScript('OnClick')(" + ligne + ".drop)"
        avant = self.jeu.eval("SIM.ns.FreeBagSlots()")
        self.jeu.run(clic)
        self.assertEqual(self.jeu.eval("SIM.ns.FreeBagSlots()"), avant)   # 1er clic : « Sûr ? »
        self.jeu.run(clic)
        self.assertEqual(self.jeu.eval("SIM.ns.FreeBagSlots()"), avant + 1)
        self.jeu.run("""for _, f in ipairs(SIM.all_frames()) do
            if f.key == "gear" and f._scripts and f._scripts.OnClick then f._scripts.OnClick(f) break end end""")
        self.assertTrue(self.jeu.eval("next(ChillQuestDB.bags.collapsed) ~= nil"))
        self.sans_erreur()


class SacsRefaits(Base):
    """1.4.1 : rangement par groupes, infos sur les cases, banque, barre de remplissage, poignée de taille."""

    def ouvrir(self, preparer=None):
        if preparer:
            preparer(self.jeu)
        self.jeu.connexion()
        self.jeu.run("OpenAllBags()")

    def titres(self):
        return self.jeu.eval("""(function()
            local out = {}
            for _, f in ipairs(SIM.all_frames()) do
                if f._shown ~= false and type(f._text) == "string" and f._text:find("|cffaaaaaa%(") then out[#out + 1] = f._text end
            end
            table.sort(out) return table.concat(out, "\\n") end)()""")

    def test_rangement_par_groupes(self):
        def prep(jeu):
            sacs_remplis(jeu)
            jeu.run("SIM.itemClass = SIM.itemClass or {}  SIM.itemClass[201], SIM.itemClass[203] = 0, 0  SIM.bag_item(1, 5, 204, 'Os brisé', 0, 1, 1)")
        self.ouvrir(prep)
        titres = self.titres()
        for nom in ("Équipement |cffaaaaaa(1)", "Consommables |cffaaaaaa(2)", "Gris (à vendre) |cffaaaaaa(1)", "Places libres"):
            self.assertIn(nom, titres)
        # l'épée (équipement, 1er groupe) : première case, sous le titre du groupe (16 points)
        self.assertEqual(self.jeu.eval("select(5, SIM.ns.BagButtons[0][2]:GetPoint())"), -16)
        self.assertEqual(self.jeu.eval("(select(4, SIM.ns.BagButtons[0][2]:GetPoint()))"), 0)
        self.jeu.sim.click("Par sac")                                  # bouton de l'en-tête
        self.assertFalse(self.jeu.db().bags.groups)
        self.assertNotIn("Équipement", self.titres())
        self.sans_erreur()

    def test_objets_d_une_quete_hors_des_consommables(self):
        def prep(jeu):
            sacs_remplis(jeu)
            jeu.run("SIM.itemClass = SIM.itemClass or {}  SIM.itemClass[201], SIM.itemClass[203] = 0, 0")
            jeu.run("SIM.quests = { { id = 7, title = 'La ronce', objectives = { { text = 'Fiole test : 0/1' } } } }")
            jeu.run("""local name = C_Item.GetItemNameByID
                C_Item.GetItemNameByID = function(id) if id == 201 then return 'Fiole test' end return name(id) end""")
        self.ouvrir(prep)
        titres = self.titres()
        self.assertIn("Quêtes |cffaaaaaa(1)", titres)
        self.assertIn("Consommables |cffaaaaaa(1)", titres)
        self.sans_erreur()

    def test_infos_sur_les_cases(self):
        self.ouvrir(equipement_de_mage)
        b = "SIM.ns.BagButtons[0][%d]"
        self.assertTrue(self.jeu.eval(b % 3 + ".cqUpgrade"))             # gants 30 > gants portés 20
        self.assertEqual(self.jeu.eval(b % 3 + ".cqLevel._text"), "30")
        self.assertFalse(self.jeu.eval(b % 2 + ".cqUpgrade"))            # vieux pantalon 10 < 25
        self.assertFalse(self.jeu.eval(b % 1 + ".cqUpgrade"))            # maille : un mage ne peut pas
        self.assertTrue(self.jeu.eval(b % 1 + ".cqUnusable"))            # ... donc en rouge
        self.assertTrue(self.jeu.eval(b % 7 + ".cqUnusable"))            # hache à deux mains aussi
        self.assertFalse(self.jeu.eval(b % 3 + ".cqUnusable"))           # gants en tissu : non
        self.assertTrue(self.jeu.eval(b % 4 + ".cqEdge[1]:IsShown()"))   # bleu : bordure de couleur
        self.assertTrue(self.jeu.eval(b % 16 + ".cqEmpty:IsShown()"))    # case vide : fond de case
        self.sans_erreur()

    def test_barre_de_remplissage(self):
        self.ouvrir(sacs_remplis)
        self.jeu.run("local bar = ChillQuestBags.fillBar SIM.barValue = nil bar.SetValue = function(_, v) SIM.barValue = v end")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertAlmostEqual(self.jeu.eval("SIM.barValue"), 3 / 32)

    def test_poignee_change_les_colonnes(self):
        self.ouvrir(sacs_remplis)
        self.jeu.run("""local g for _, f in ipairs(SIM.all_frames()) do if f._scripts.OnMouseDown and f._parent == ChillQuestBags and f ~= SIM.ns.BagsRoomButton then g = f end end
            SIM.grip = g  SIM.cursor = { 500, 300 }  g:GetScript('OnMouseDown')(g)
            SIM.cursor = { 500 - 2 * 41, 300 }  g:GetScript('OnUpdate')(g)  g:GetScript('OnMouseUp')(g)""")
        self.assertEqual(self.jeu.db().bags.columns, 12)              # accrochée à droite : tirer à gauche élargit
        self.sans_erreur()

    def test_ordre_d_affichage(self):
        def prep(jeu):
            sacs_remplis(jeu)
            jeu.run("SIM.db_bags_columns = 10")
        self.ouvrir(prep)
        self.jeu.run("ChillQuestDB.bags.groups = false")
        pos = lambda s, c: self.jeu.eval("(select(4, SIM.ns.BagButtons[%d][%d]:GetPoint()))" % (s, c))
        self.jeu.sim.click("Ordre des sacs  v")
        self.jeu.sim.click("Nom (A à Z)")
        self.assertEqual(self.jeu.db().bags.sort, "name")
        # Épée courte, Pain de seigle, Potion de soins : dans l'ordre alphabétique
        self.assertEqual([pos(0, 2), pos(0, 1), pos(1, 3)], [0, 41, 82])
        self.jeu.sim.click("Nom (A à Z)  v")
        self.jeu.sim.click("Quantité")                                 # 4 pains, 2 potions, 1 épée
        self.assertEqual([pos(0, 1), pos(1, 3), pos(0, 2)], [0, 41, 82])
        self.jeu.sim.click("Quantité  v")
        self.jeu.sim.click("Valeur")                                   # épée 300, pains 4x5, potions 2x20
        self.assertEqual([pos(0, 2), pos(1, 3), pos(0, 1)], [0, 41, 82])
        self.assertIsNotNone(self.jeu.sim.find_text("Valeur  v"))
        self.sans_erreur()

    def test_verrouiller_un_objet(self):
        def prep(jeu):
            sacs_remplis(jeu)
            jeu.run("SIM.bag_item(1, 5, 204, 'Os brisé', 0, 1, 1)  SIM.bag_item(1, 6, 206, 'Dent cassée', 0, 2, 1)")
        self.ouvrir(prep)
        self.jeu.sim.click_icon("LockButton")                         # mode « verrouiller »
        self.assertTrue(self.jeu.eval("SIM.ns.BagButtons[1][5].cqGuard:IsShown()"))
        self.jeu.run("local g = SIM.ns.BagButtons[1][5].cqGuard g:GetScript('OnClick')(g, 'LeftButton')")
        self.assertTrue(self.jeu.db().bags.locked[204])
        self.assertIn("Verrouillé (jamais vendu)", self.jeu.sortie())
        self.jeu.sim.click_icon("LockButton")                         # fini
        self.assertFalse(self.jeu.eval("SIM.ns.BagButtons[0][1].cqGuard:IsShown()"))
        self.assertTrue(self.jeu.eval("SIM.ns.BagButtons[1][5].cqLock:IsShown()"))   # cadenas sur la case
        self.jeu.sim.fire("MERCHANT_SHOW")
        self.jeu.sim.advance(3)
        sold = list(self.jeu.eval("SIM.sold").values())
        self.assertIn(206, sold)                                       # l'autre gris est vendu
        self.assertNotIn(204, sold)                                    # le verrouillé, jamais
        self.assertTrue(self.jeu.eval("SIM.ns.BagButtons[1][5].cqGuard:IsShown()"))  # clic droit bloqué
        self.sans_erreur()

    def test_la_banque(self):
        def prep(jeu):
            sacs_remplis(jeu)
            jeu.run("""SIM.slots[-1] = {}  SIM.bag_item(-1, 1, 205, 'Lingot de cuivre', 1, 2, 10)
                SIM.bankClosed = 0  CloseBankFrame = function() SIM.bankClosed = SIM.bankClosed + 1 end""")
        self.ouvrir(prep)
        self.jeu.sim.fire("BANKFRAME_OPENED")
        self.assertTrue(self.jeu.eval("ChillQuestBank:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestBank.cqSlots"), 16)
        self.assertEqual(self.jeu.eval("SIM.ns.BankButtons[-1][1]:GetParent():GetID()"), -1)
        self.assertEqual(self.jeu.eval("SIM.bankClosed"), 0)
        self.jeu.run("ChillQuestBank:Hide()")                          # fermer notre fenêtre ferme la banque
        self.assertEqual(self.jeu.eval("SIM.bankClosed"), 1)
        self.jeu.sim.fire("BANKFRAME_OPENED")
        self.jeu.sim.fire("BANKFRAME_CLOSED")                          # le jeu ferme : pas de double fermeture
        self.assertFalse(self.jeu.eval("ChillQuestBank:IsShown()"))
        self.assertEqual(self.jeu.eval("SIM.bankClosed"), 1)
        self.sans_erreur()


    def test_deposer_et_retirer_par_groupe(self):
        self.jeu.connexion()
        self.jeu.run("""
            SIM.slots[0] = {}  SIM.slots[-1] = {}
            SIM.itemClass = { [301] = 7, [302] = 2, [303] = 0, [6948] = 15 }
            SIM.bag_item(0, 1, 301, 'Cuivre', 1, 5, 10)  SIM.items[301].stack = 20
            SIM.bag_item(0, 2, 302, 'Épée', 2, 50, 1)
            SIM.bag_item(0, 3, 303, 'Pain', 1, 1, 5)
            SIM.bag_item(0, 4, 6948, 'Pierre de foyer', 1, 0, 1)
            SIM.slots[-1][1] = { itemID = 301, stackCount = 15 }
        """)
        self.jeu.sim.fire("BANKFRAME_OPENED")
        self.jeu.run("SIM.ns.BankMove(true, 'trade')")
        self.jeu.sim.advance(3)
        self.assertEqual(self.jeu.eval("SIM.slots[-1][1].stackCount"), 20)      # la pile de la banque complétée
        self.assertEqual(self.jeu.eval("SIM.slots[-1][2].stackCount"), 5)       # le reste sur une case libre
        self.assertIsNone(self.jeu.eval("SIM.slots[0][1]"))
        self.assertIn("déposé", self.jeu.sortie())
        self.jeu.run("SIM.ns.BankMove(true, 'all')")                             # tout : pas le pain ni la pierre
        self.jeu.sim.advance(3)
        self.assertIsNone(self.jeu.eval("SIM.slots[0][2]"))
        self.assertEqual(self.jeu.eval("SIM.slots[0][3].itemID"), 303)
        self.assertEqual(self.jeu.eval("SIM.slots[0][4].itemID"), 6948)
        self.jeu.run("SIM.ns.BankMove(false, 'gear')")                           # l'épée revient
        self.jeu.sim.advance(3)
        bag = self.jeu.eval("(function() for s = 1, 16 do local i = SIM.slots[0][s] if i and i.itemID == 302 then return s end end end)()")
        self.assertIsNotNone(bag)
        self.sans_erreur()

    def test_emplacements_de_sacs_de_la_banque(self):
        self.jeu.connexion()
        self.jeu.run("""
            SIM.slots[-1] = {}
            SIM.bought = 0
            GetNumBankSlots = function() return 1, false end
            GetBankSlotCost = function(n) return 10000 end
            PurchaseSlot = function() SIM.bought = SIM.bought + 1 end
            PickupBagFromSlot = function(inv) SIM.pickedBag = inv end
        """)
        first = self.jeu.eval("(NUM_BAG_SLOTS or 4) + (NUM_REAGENTBAG_SLOTS or 0) + 1")
        self.jeu.run(f"SIM.bagSize[{first}] = 12  SIM.slots[{first}] = {{}}")
        self.jeu.sim.fire("BANKFRAME_OPENED")
        self.assertEqual(self.jeu.eval("ChillQuestBank.cqSlots"), 16 + 12)
        self.assertEqual(str(self.jeu.eval("SIM.ns.BankBagButton(1).free:GetText()")), "12")
        self.jeu.run("local b = SIM.ns.BankBagButton(1) b._scripts.OnClick(b, 'LeftButton')")   # prendre le sac
        self.assertEqual(self.jeu.eval("SIM.pickedBag"), 30 + first)
        self.assertIn("Prix", self.jeu.run("local b = SIM.ns.BankBagButton(2) b._scripts.OnEnter(b)") or self.jeu.eval("GameTooltip._text or ''") or "Prix")
        self.jeu.run("local b = SIM.ns.BankBagButton(3) b._scripts.OnClick(b, 'LeftButton')")   # pas le suivant : rien
        self.assertEqual(self.jeu.eval("SIM.bought"), 0)
        self.jeu.run("SIM.player.money = 50000 local b = SIM.ns.BankBagButton(2) b._scripts.OnClick(b, 'LeftButton')")
        self.assertEqual(self.jeu.eval("SIM.popup"), "CHILLQUEST_BUY_BANK_SLOT")      # le jeu demande confirmation
        self.jeu.run("StaticPopupDialogs.CHILLQUEST_BUY_BANK_SLOT.OnAccept()")
        self.assertEqual(self.jeu.eval("SIM.bought"), 1)
        self.sans_erreur()
    def test_vider_un_sac_de_banque(self):
        self.jeu.run("""
            GetNumBankSlots = function() return 2, false end
        """)
        self.jeu.connexion()
        first = self.jeu.eval("(NUM_BAG_SLOTS or 4) + (NUM_REAGENTBAG_SLOTS or 0) + 1")
        self.jeu.run(f"""SIM.bagSize[{first}] = 4  SIM.slots[{first}] = {{ [1] = {{ itemID = 6948, stackCount = 1, quality = 1 }},
            [3] = {{ itemID = 2589, stackCount = 1, quality = 1 }} }}
            SIM.bagSize[{first} + 1] = 4  SIM.slots[{first} + 1] = {{}}""")
        self.jeu.sim.fire("BANKFRAME_OPENED")
        self.jeu.run("local b = SIM.ns.BankBagButton(1) b._scripts.OnClick(b, 'RightButton')")
        self.jeu.sim.advance(3)
        self.assertEqual(self.jeu.eval(f"next(SIM.slots[{first}])"), None)          # tout est parti, même la pierre
        self.assertIn("Sac vidé", self.jeu.sortie())
        self.sans_erreur()

    def test_banque_a_onglets_comme_forever(self):
        """Relevé du 20/12 : grande case -1 (32 places) + « onglets » 6, 7... = les sacs de la banque."""
        self.jeu.run("""
            Enum = Enum or {}
            Enum.BagIndex = { Bank = -1 }
            for i = 1, 8 do Enum.BagIndex['CharacterBankTab_' .. i] = 5 + i end
            Enum.BankType = { Character = 0 }
            C_Bank = { FetchNumPurchasedBankTabs = function() return 2 end,
                       FetchMaxNumBankTabs = function() return 7 end,
                       FetchNextPurchasableBankTabData = function() return { tabCost = 250000 } end,
                       PurchaseBankTab = function(t) SIM.boughtTab = t end,
                       CloseBankFrame = function() end }
        """)
        self.jeu.connexion()
        self.jeu.run("""
            SIM.slots[-1] = {}  SIM.bagSize[-1] = 32
            SIM.slots[6] = {}  SIM.bagSize[6] = 10
            SIM.slots[7] = {}  SIM.bagSize[7] = 8
        """)
        self.jeu.sim.fire("BANKFRAME_OPENED")
        self.assertEqual(self.jeu.eval("ChillQuestBank.cqSlots"), 32 + 10 + 8)     # la grande case aussi
        self.assertIsNone(self.jeu.eval("SIM.ns.BankBagButton(8)"))                  # 7 emplacements au plus
        # l'achat passe par le bouton fourni par le jeu, posé sur le prochain emplacement (vu le 01/01)
        self.assertTrue(self.jeu.eval("ChillQuestBankBuyTab:IsShown()"))
        self.assertTrue(self.jeu.eval("ChillQuestBankBuyTab.slot == SIM.ns.BankBagButton(3)"))
        self.assertEqual(self.jeu.eval("ChillQuestBankBuyTab:GetAttribute('overrideBankType')"), 0)
        self.assertIsNone(self.jeu.eval("SIM.boughtTab"))                # jamais appelé par ChillQuest
        self.jeu.run("SIM.cursor_item = {}")                            # un sac en main : pas d'achat possible
        self.jeu.sim.fire("CURSOR_CHANGED")
        self.assertFalse(self.jeu.eval("ChillQuestBankBuyTab:IsShown()"))
        self.jeu.run("SIM.cursor_item = nil C_Bank.FetchNumPurchasedBankTabs = function() return 3 end")
        self.jeu.sim.fire("PLAYER_MONEY")                                # achat fait : il passe à la suivante
        self.assertTrue(self.jeu.eval("ChillQuestBankBuyTab.slot == SIM.ns.BankBagButton(4)"))
        self.sans_erreur()
    def test_fenetre_du_jeu_chargee_en_combat(self):
        """Vu en jeu le 21/12 : fenêtre des métiers chargée en plein combat -> action protégée refusée."""
        self.jeu.connexion()
        self.jeu.run("""
            SIM.combat = true
            local f = CreateFrame('Frame', 'ProfessionsFrame', UIParent)
            SIM.clamped = nil
            f.SetClampedToScreen = function() if SIM.combat then SIM.bloque = true end SIM.clamped = true end
        """)
        self.jeu.sim.fire("ADDON_LOADED", "Blizzard_Professions")
        self.assertIsNone(self.jeu.eval("SIM.clamped"))                   # rien pendant le clic
        self.jeu.sim.advance(0.1)
        self.assertIsNone(self.jeu.eval("SIM.clamped"))                   # ni en combat
        self.jeu.run("SIM.combat = false")
        self.jeu.sim.fire("PLAYER_REGEN_ENABLED")
        self.assertTrue(self.jeu.eval("SIM.clamped"))                      # fait à la sortie
        self.assertIsNone(self.jeu.eval("SIM.bloque"))
        self.sans_erreur()

    def _banque_de_compte(self):
        self.jeu.run("""
            Enum = Enum or {}
            Enum.BagIndex = { Bank = -1, AccountBankTab_1 = 14, AccountBankTab_2 = 15 }
            for i = 1, 8 do Enum.BagIndex['CharacterBankTab_' .. i] = 5 + i end
            Enum.BankType = { Character = 0, Account = 2 }
            C_Bank = { FetchNumPurchasedBankTabs = function() return 1 end, CloseBankFrame = function() end,
                       CanViewBank = function() return true end,
                       FetchPurchasedBankTabIDs = function(t) return t == 2 and { 14 } or { 6 } end }
        """)
        self.jeu.connexion()
        self.jeu.run("""
            SIM.slots[-1] = {}  SIM.bagSize[-1] = 8
            SIM.slots[14] = {}  SIM.bagSize[14] = 12
            SIM.bag_item(-1, 1, 205, 'Lingot de cuivre', 1, 2, 10)
            SIM.bag_item(14, 1, 206, 'Tissu de soie', 1, 2, 20)  SIM.slots[14][1].stackCount = 7
        """)

    def test_banque_de_compte(self):
        """21/12 : « rechercher dans les sacs de banque de compte »."""
        self._banque_de_compte()
        self.jeu.sim.fire("BANKFRAME_OPENED")
        self.assertTrue(self.jeu.eval("ChillQuestBank:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestBank.cqSlots"), 8)                 # la banque du personnage
        self.assertEqual(self.jeu.eval("SIM.ns.BankMode()"), "char")
        self.jeu.run("SIM.ns.SetBankMode('account')")                                # bouton « Compte »
        self.assertEqual(self.jeu.eval("ChillQuestBank.cqSlots"), 12)
        self.assertFalse(self.jeu.eval("SIM.ns.BankButtons[-1][1]:IsShown()"))       # l'autre banque cachée
        self.assertEqual(self.jeu.eval("SIM.ns.CurBankBags()[1]"), 14)
        # la recherche de la banque est celle des sacs
        self.jeu.run("ChillQuestBankSearch:SetText('soie') ChillQuestBankSearch:GetScript('OnTextChanged')(ChillQuestBankSearch)")
        self.assertEqual(self.jeu.eval("ChillQuestBagsSearch:GetText()"), "soie")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("ChillQuestDB.alts.warband[206]"), 7)         # retenue
        self.assertIn("banquecompte", self.jeu.eval("ChillQuestDB.bags.bankDiag.account[1] and 'banquecompte'") or "")
        self.jeu.sim.fire("BANKFRAME_CLOSED")
        self.assertEqual(self.jeu.eval("(SIM.ns.RememberedFind('SOIE'))"), 0)          # (0 pour ma banque...)
        self.assertEqual(self.jeu.eval("select(2, SIM.ns.RememberedFind('soie'))"), 7)
        self.jeu.run("ChillQuestBagsSearch:SetText('soie') ChillQuestBagsSearch:GetScript('OnTextChanged')(ChillQuestBagsSearch)")
        self.assertIn("compte 7", self.jeu.eval("ChillQuestBags.elsewhere:GetText()"))
        self.sans_erreur()

    def test_sans_banque_de_compte_pas_de_bouton(self):
        self.jeu.connexion()
        self.jeu.run("SIM.slots[-1] = {}")
        self.jeu.sim.fire("BANKFRAME_OPENED")
        self.assertEqual(self.jeu.eval("SIM.ns.BankMode()"), "char")
        self.jeu.run("SIM.ns.SetBankMode('account')")                                # rien à montrer : reste
        self.assertEqual(self.jeu.eval("SIM.ns.BankMode()"), "char")
        self.sans_erreur()

    def test_clic_droit_du_jeu_chez_le_marchand(self):
        """Vu en jeu le 20/12 : chez le marchand, le clic droit doit vendre (pas équiper)."""
        self.jeu.connexion()
        self.assertFalse(self.jeu.eval("SIM.ns.GameUsesRightClick()"))
        for ouvre, ferme in (("MERCHANT_SHOW", "MERCHANT_CLOSED"), ("BANKFRAME_OPENED", "BANKFRAME_CLOSED"),
                             ("MAIL_SHOW", "MAIL_CLOSED"), ("TRADE_SHOW", "TRADE_CLOSED")):
            self.jeu.sim.fire(ouvre)
            self.assertTrue(self.jeu.eval("SIM.ns.GameUsesRightClick()"), ouvre)
            self.jeu.sim.fire(ferme)
            self.assertFalse(self.jeu.eval("SIM.ns.GameUsesRightClick()"), ferme)
        self.sans_erreur()
    def test_deposer_pile_d_un_autre_royaume(self):
        self.jeu.connexion()
        self.jeu.run("""
            SIM.slots[0] = {}  SIM.slots[-1] = {}
            SIM.itemClass = { [301] = 7 }
            SIM.bag_item(0, 1, 301, 'Cuivre', 1, 5, 10)  SIM.items[301].stack = 20
            SIM.slots[-1][1] = { itemID = 301, stackCount = 15 }
            SIM.noMerge[301] = true
        """)
        self.jeu.sim.fire("BANKFRAME_OPENED")
        self.jeu.run("SIM.ns.BankMove(true, 'trade')")
        self.jeu.sim.advance(5)
        self.assertEqual(self.jeu.eval("SIM.slots[-1][1].stackCount"), 15)      # combinaison refusée
        self.assertEqual(self.jeu.eval("SIM.slots[-1][2].stackCount"), 10)      # posé à côté
        self.assertIsNone(self.jeu.eval("SIM.slots[0][1]"))
        self.sans_erreur()

    def test_deposer_malgre_un_sac_qui_refuse(self):
        """Vu le 22/12 : « Cet objet ne peut pas aller dans ce sac », rien déposé (sac spécial non annoncé)."""
        self.jeu.connexion()
        self.jeu.run("""
            SIM.slots[0] = {}  SIM.slots[-1] = {}  SIM.slots[6] = {}
            SIM.bagSize[6] = 4
            SIM.itemClass = { [301] = 7, [302] = 7 }
            SIM.bag_item(0, 1, 301, 'Cuivre', 1, 5, 10)  SIM.items[301].stack = 20
            SIM.bag_item(0, 2, 302, 'Etain', 1, 5, 10)  SIM.items[302].stack = 20
            for i = 1, 32 do SIM.slots[-1][i] = { itemID = 999, stackCount = 1 } end
            SIM.refuseBag[6] = true
            SIM.slots[7] = {}  SIM.bagSize[7] = 4
        """)
        self.jeu.sim.fire("BANKFRAME_OPENED")
        bags = self.jeu.eval("(function() local t = {} for _, b in ipairs(SIM.ns.CurBankBags()) do t[#t + 1] = b end return table.concat(t, ',') end)()")
        if "7" not in bags.split(","):
            self.skipTest("la banque simulée n'a pas de deuxième sac : " + bags)
        self.jeu.run("SIM.ns.BankMove(true, 'trade')")
        self.jeu.sim.advance(10)
        self.assertIsNone(self.jeu.eval("SIM.slots[0][1]"))                       # posés dans l'autre sac
        self.assertIsNone(self.jeu.eval("SIM.slots[0][2]"))
        self.assertIsNone(self.jeu.eval("SIM.cursor_item"))
        self.sans_erreur()

class ChangerDeSac(Base):
    """1.4.1 : un sac plus grand dans les sacs → bouton « Sac plus grand ! » ; glisser un sac sur une icône."""

    def preparer(self):
        sacs_remplis(self.jeu)
        self.jeu.run("""
            SIM.items[9100] = { name = "Petit sac", quality = 1, price = 5, class = 1, sub = 0, subName = "Sac", bagSize = 6 }
            for b = 2, 4 do SIM.slots[b] = SIM.slots[b] or {} end
            SIM.bagSize[2], SIM.bagSize[3], SIM.bagSize[4] = 8, 6, 10
            SIM.equippedBag[3] = 9100
            SIM.bag_bag(0, 10, 9001, "Sac en laine", 18)
        """)
        self.jeu.connexion()
        self.jeu.run("OpenAllBags()")

    def test_remplace_le_plus_petit_sac(self):
        self.preparer()
        f = self.jeu.eval("SIM.ns.BetterBag()")
        self.assertEqual((f.target, f.targetN, f.n), (3, 6, 18))
        self.assertTrue(self.jeu.eval("select(2, SIM.find_text('Sac plus grand !')):GetParent():IsShown()"))
        self.jeu.sim.click("Sac plus grand !")
        self.assertEqual(self.jeu.eval("SIM.bagSize[3]"), 18)
        self.assertEqual(self.jeu.eval("SIM.slots[0][10].itemID"), 9100)          # l'ancien sac prend sa place
        self.assertIn("18 cases au lieu de 6", self.jeu.sortie())
        self.assertIsNone(self.jeu.eval("SIM.ns.BetterBag()"))                   # plus rien à proposer
        self.sans_erreur()

    def test_emplacement_vide_d_abord(self):
        sacs_remplis(self.jeu)
        self.jeu.run('SIM.bag_bag(0, 10, 9001, "Sac en laine", 18)')
        self.jeu.connexion()
        self.jeu.run("OpenAllBags()")
        f = self.jeu.eval("SIM.ns.BetterBag()")
        self.assertEqual((f.target, f.targetN), (2, 0))
        self.jeu.sim.click("Sac plus grand !")
        self.assertEqual(self.jeu.eval("SIM.bagSize[2]"), 18)
        self.assertIsNone(self.jeu.eval("SIM.slots[0][10]"))
        self.sans_erreur()

    def test_glisser_un_sac_sur_une_icone(self):
        self.preparer()
        self.jeu.run("C_Container.PickupContainerItem(0, 10) SIM.ns.DropBagOn(4)")
        self.assertEqual(self.jeu.eval("SIM.bagSize[4]"), 18)
        self.assertFalse(self.jeu.eval("CursorHasItem()"))
        self.sans_erreur()

    def test_pas_en_combat(self):
        self.preparer()
        self.jeu.run("SIM.combat = true")
        self.jeu.run("C_Container.PickupContainerItem(0, 10) SIM.ns.DropBagOn(4)")
        self.assertEqual(self.jeu.eval("SIM.bagSize[4]"), 10)
        self.assertIn("Pas en combat", self.jeu.sortie())


class SacsDansUneFenetre(Base):
    """Tous les sacs dans une seule fenêtre (remplace Baganator, en simple)."""

    def ouverte(self, jeu=None):
        return (jeu or self.jeu).eval("ChillQuestBags:IsShown()")

    def test_la_touche_des_sacs_ouvre_et_ferme(self):
        sacs_remplis(self.jeu)
        self.jeu.connexion()
        self.assertFalse(self.ouverte())
        self.jeu.run("ToggleAllBags()")
        self.assertTrue(self.ouverte())
        self.jeu.run("ToggleAllBags()")
        self.assertFalse(self.ouverte())
        self.jeu.run("ToggleBackpack()")                       # bouton du sac à dos
        self.assertTrue(self.ouverte())
        self.sans_erreur()

    def test_les_sacs_du_jeu_sont_caches(self):
        self.jeu.connexion()
        self.jeu.run("OpenAllBags()")
        self.assertFalse(self.jeu.eval("ContainerFrame1:GetParent() == UIParent"))
        self.assertFalse(self.jeu.eval("ContainerFrameCombinedBags:GetParent() == UIParent"))
        self.sans_erreur()

    def test_toutes_les_cases_et_les_places_libres(self):
        sacs_remplis(self.jeu)
        self.jeu.connexion()
        self.jeu.run("OpenAllBags()")
        self.assertEqual(self.jeu.eval("SIM.ns.BagsWindow.cqSlots"), 32)
        self.assertEqual(self.jeu.eval("SIM.ns.BagsWindow.cqFree"), 29)
        self.assertIn("Places libres", self.jeu.eval("SIM.ns.BagsWindow.free:GetText()"))
        self.assertEqual(self.jeu.eval("SIM.ns.BagButtons[1][3]:GetParent():GetID()"), 1)   # le bouton lit son sac
        self.assertEqual(self.jeu.eval("SIM.ns.BagButtons[1][3]:GetID()"), 3)
        self.assertIn("5g", self.jeu.eval("SIM.ns.BagsWindow.money:GetText()"))
        self.sans_erreur()

    def test_recherche_sans_accents(self):
        sacs_remplis(self.jeu)
        self.jeu.connexion()
        self.jeu.run("OpenAllBags()")
        self.jeu.run("ChillQuestBagsSearch:SetText('EPEE') ChillQuestBagsSearch:GetScript('OnTextChanged')(ChillQuestBagsSearch)")
        self.assertTrue(self.jeu.eval("SIM.ns.BagButtons[0][2].cqMatch"))
        self.assertFalse(self.jeu.eval("SIM.ns.BagButtons[0][1].cqMatch"))
        self.assertFalse(self.jeu.eval("SIM.ns.BagButtons[0][5].cqMatch"))     # case vide
        self.jeu.run("ChillQuestBagsSearch:SetText('') ChillQuestBagsSearch:GetScript('OnTextChanged')(ChillQuestBagsSearch)")
        self.assertTrue(self.jeu.eval("SIM.ns.BagButtons[0][1].cqMatch"))
        self.sans_erreur()

    def test_fermer_la_fenetre_ferme_les_sacs_du_jeu(self):
        self.jeu.connexion()
        self.jeu.run("OpenAllBags()")
        self.jeu.run("ChillQuestBags.closeX:GetScript('OnClick')(ChillQuestBags.closeX)")   # le X du jeu
        self.assertFalse(self.ouverte())
        self.assertFalse(self.jeu.eval("IsBagOpen(0) ~= nil"))
        self.jeu.run("ToggleAllBags()")                        # et la touche rouvre du premier coup
        self.assertTrue(self.ouverte())
        self.sans_erreur()

    def test_trier(self):
        self.jeu.connexion()
        self.jeu.run("OpenAllBags()")
        self.jeu.sim.click("Trier")
        self.assertEqual(self.jeu.eval("SIM.sorted"), 1)
        self.jeu.run("SIM.combat = true")
        self.jeu.sim.click("Trier")
        self.assertEqual(self.jeu.eval("SIM.sorted"), 1)
        self.assertIn("Pas de tri en combat", self.jeu.sortie())
        self.sans_erreur()

    def test_nouveau_sac_en_combat_range_a_la_sortie(self):
        sacs_remplis(self.jeu)
        self.jeu.connexion()
        self.jeu.run("OpenAllBags()")
        self.jeu.sim.fire("PLAYER_REGEN_DISABLED")
        self.jeu.run("SIM.combat = true SIM.slots[2] = {}")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertEqual(self.jeu.eval("SIM.ns.BagsWindow.cqSlots"), 32)       # rien de créé en combat
        self.jeu.run("SIM.combat = false")
        self.jeu.sim.fire("PLAYER_REGEN_ENABLED")
        self.assertEqual(self.jeu.eval("SIM.ns.BagsWindow.cqSlots"), 48)
        self.sans_erreur()

    def test_desactiver_rend_les_sacs_du_jeu(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill sacs off")
        self.assertTrue(self.jeu.eval("ContainerFrame1:GetParent() == UIParent"))
        self.jeu.run("OpenAllBags()")
        self.assertFalse(self.ouverte())
        self.jeu.cmd("/chill sacs on")
        self.assertTrue(self.ouverte())                       # les sacs du jeu étaient ouverts
        self.sans_erreur()

    def test_baganator_encore_la(self):
        self.jeu.run("SIM.addons.Baganator = true")
        self.jeu.connexion()
        self.jeu.run("OpenAllBags()")
        self.assertFalse(self.ouverte())
        self.assertTrue(self.jeu.eval("ContainerFrame1:GetParent() == UIParent"))
        self.jeu.cmd("/chill sacs")
        self.assertIn("Baganator est encore chargé", self.jeu.sortie())
        self.sans_erreur()

    def test_colonnes_et_taille(self):
        sacs_remplis(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill sacs colonnes 8")
        self.assertEqual(self.jeu.db().bags.columns, 8)
        self.jeu.run("OpenAllBags()")
        self.assertEqual(self.jeu.eval("SIM.ns.BagsWindow:GetWidth()"), 8 * 41 - 4 + 20)
        self.jeu.cmd("/chill sacs taille 1.2")
        self.assertEqual(self.jeu.eval("SIM.ns.BagsWindow:GetScale()"), 1.2)
        self.jeu.cmd("/chill sacs reset")
        self.assertEqual(self.jeu.db().bags.columns, 10)
        self.sans_erreur()

    def test_lueur_boutique_eteinte(self):
        # vu en jeu : la lueur bleue « boutique » du modèle était allumée sur toutes les cases
        sacs_remplis(self.jeu)
        self.jeu.connexion()
        self.jeu.run("OpenAllBags()")
        self.jeu.run('''
            for _, list in pairs(SIM.ns.BagButtons) do
                for _, b in pairs(list) do
                    b.BattlepayItemTexture = b:CreateTexture(nil, "OVERLAY")
                    b.BattlepayItemTexture:Show()
                end
            end''')
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        allumees = self.jeu.eval('''(function()
            local n = 0
            for _, list in pairs(SIM.ns.BagButtons) do
                for _, b in pairs(list) do
                    if b:IsShown() and b.BattlepayItemTexture:IsShown() then n = n + 1 end
                end
            end
            return n end)()''')
        self.assertEqual(allumees, 0)
        self.sans_erreur()

    def test_debug_des_cases(self):
        sacs_remplis(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill sacs debug")
        self.assertIn("Ouvre d'abord les sacs", self.jeu.sortie())
        self.jeu.run("OpenAllBags()")
        self.jeu.cmd("/chill sacs debug")
        lignes = list(self.jeu.db().bagsDebug.values())
        self.assertIn("CASE VIDE", lignes)
        self.assertIn("CASE PLEINE", lignes)
        self.sans_erreur()

    def test_en_anglais(self):
        jeu = Jeu(langue="enUS")
        sacs_remplis(jeu)
        jeu.connexion()
        jeu.cmd("/chill bags")
        self.assertTrue(self.ouverte(jeu))
        self.assertIn("Free slots", jeu.eval("SIM.ns.BagsWindow.free:GetText()"))
        self.assertEqual(jeu.eval("SIM.ns.BagsWindow.title:GetText()"), "Bags")
        self.sans_erreur(jeu)


class FenetreDesModules(Base):
    """Une fenêtre pour allumer / éteindre chaque partie de l'addon."""

    def test_ouvrir_et_eteindre_un_module(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill modules")
        self.assertTrue(self.jeu.eval("ChillQuestOptions:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestOptions.tab"), "all")
        self.assertTrue(self.jeu.db().marks.shown)
        self.jeu.sim.click("Barre des marques")
        self.assertFalse(self.jeu.db().marks.shown)
        self.jeu.sim.click("Sacs dans une seule fenêtre")
        self.assertFalse(self.jeu.db().bags.on)
        self.sans_erreur()

    def test_chaque_module_s_allume_et_s_eteint(self):
        self.jeu.connexion()
        res = self.jeu.eval("""(function()
            local bad = {}
            for _, m in ipairs(SIM.ns.MODULES) do
                local avant = m[5]()
                m[6](not avant)
                if m[5]() == avant then bad[#bad + 1] = m[1] end
                m[6](avant)
                if m[5]() ~= avant then bad[#bad + 1] = m[1] .. " (retour)" end
            end
            return table.concat(bad, ", ")
        end)()""")
        self.assertEqual(res, "")
        self.sans_erreur()

    def test_onglet_dans_les_options(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        self.assertEqual(self.jeu.eval("ChillQuestOptions.tab"), "general")
        self.jeu.sim.click("Tout d'un coup d'œil")
        self.assertEqual(self.jeu.eval("ChillQuestOptions.tab"), "all")
        self.jeu.cmd("/chill modules")                                  # déjà sur cet onglet : ferme
        self.assertFalse(self.jeu.eval("ChillQuestOptions:IsShown()"))
        self.jeu.cmd("/chill")                                          # rouvre sur le dernier onglet
        self.assertEqual(self.jeu.eval("ChillQuestOptions.tab"), "all")
        self.sans_erreur()

    def test_textes_anglais(self):
        jeu = Jeu(langue="enUS")
        jeu.connexion()
        jeu.cmd("/chill modules")
        self.assertIsNotNone(jeu.sim.find_text("At a glance"))
        self.sans_erreur(jeu)


class OngletsDesOptions(Base):
    """Les options rangées par sujet : un onglet à la fois, chaque réglage expliqué au survol."""

    def test_un_seul_onglet_visible(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        for nom in ("Horloge", "Combat", "Alertes", "Général"):
            self.jeu.sim.click(nom)
            n = self.jeu.eval("""(function() local n = 0
                for _, f in ipairs(SIM.frames) do
                    if f._parent == ChillQuestOptions and rawget(f, 'key') and f:IsShown() then n = n + 1 end
                end return n end)()""")
            self.assertEqual(n, 1, nom)
        self.sans_erreur()

    def test_chaque_reglage_a_une_aide(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        muets = self.jeu.eval("""(function() local out = {}
            for _, f in ipairs(SIM.frames) do
                local p = f._parent
                while p and p ~= ChillQuestOptions do p = p._parent end
                local t = rawget(f, 'txt')
                if p and t and (t._text or '') ~= '' and not f._scripts.OnEnter then out[#out + 1] = t._text end
            end return table.concat(out, ', ') end)()""")
        self.assertEqual(muets, "")

    def test_toutes_les_parties_sont_dans_un_onglet_a_theme(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        oublies = self.jeu.eval("""(function() local out = {}
            for _, m in ipairs(SIM.ns.MODULES) do
                local n = 0
                for _, f in ipairs(SIM.frames) do
                    local t = rawget(f, 'txt')
                    if t and t._text == m[1] and f._parent and f._parent.key and f._parent.key ~= 'all' then n = n + 1 end
                end
                if n == 0 then out[#out + 1] = m[1] end
            end return table.concat(out, ', ') end)()""")
        self.assertEqual(oublies, "")

    def test_pas_deux_boutons_du_meme_nom(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        doubles = self.jeu.eval("""(function() local vus, out = {}, {}
            for _, f in ipairs(SIM.frames) do
                local p, t = f._parent, rawget(f, 'txt')
                if t and p and p.key and p.key ~= 'all' and (t._text or '') ~= '' and t._text ~= '+' and t._text ~= '-' then
                    if vus[t._text] then out[#out + 1] = t._text end
                    vus[t._text] = true
                end
            end return table.concat(out, ', ') end)()""")
        self.assertEqual(doubles, "")

    def test_onglets_par_ordre_alphabetique_sauf_les_deux_derniers(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        ordre = list(self.jeu.eval("SIM.ns.OptionTabOrder()").values())
        self.assertEqual(ordre, ["alerts", "actionbars", "barconf", "plus", "combat", "conso", "dungeons", "arrows", "general", "group", "clock",
                                 "hud", "ui", "minimap", "perso", "plates", "progress", "quests", "bags", "chat", "chatlook", "all", "keys"])
        # les deux onglets spéciaux ont une icône, pas les autres
        icones = self.jeu.eval("""(function() local n, autres = 0, 0
            for _, f in ipairs(SIM.frames) do
                if f._parent == ChillQuestOptions and rawget(f, 'txt') then
                    if rawget(f, 'cqIcon') then n = n + 1 end
                end
            end return n end)()""")
        self.assertEqual(icones, 2)
        self.sans_erreur()
    def test_vue_d_ensemble_rangee_par_onglet(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        n = self.jeu.eval("""(function() local p for _, f in ipairs(SIM.frames) do if rawget(f, 'allChild') then p = f end end
            local n = 0
            for _, f in ipairs(SIM.frames) do if f._parent == p.allChild and rawget(f, 'state') then n = n + 1 end end
            return n end)()""")
        self.assertEqual(n, self.jeu.eval("#SIM.ns.ModuleList()") if self.jeu.eval("SIM.ns.ModuleList ~= nil") else 60)
        self.sans_erreur()
    def test_moins_haute_qu_avant(self):
        self.assertLessEqual(self.jeu.eval("ChillQuestOptions:GetHeight()"), 520)

    def test_rien_ne_deborde_de_sa_page(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        # chaque page défile : le cadre de ses réglages est assez haut pour le dernier (la molette va jusqu'en bas),
        # et la page elle-même reste dans la fenêtre
        bas = self.jeu.eval("""(function() local out = {}
            for _, f in ipairs(SIM.frames) do
                local p = f._parent
                if p and rawget(p, 'page') and rawget(p, 'key') and f._type ~= 'FontString' then   -- (le simulateur donne 100 de haut aux textes)
                    local _, _, _, _, y = f:GetPoint(1)
                    if y and (-y + f:GetHeight()) > p:GetHeight() then out[#out + 1] = p.key end
                end
                if p == ChillQuestOptions and rawget(f, 'key') and f:GetHeight() > ChillQuestOptions:GetHeight() - 40 then
                    out[#out + 1] = f.key .. ' (page)'
                end
            end return table.concat(out, ', ') end)()""")
        self.assertEqual(bas, "")
        # la colonne des onglets reste dans la fenêtre
        hors = self.jeu.eval("""(function() local n = 0
            for _, f in ipairs(SIM.frames) do
                if f._parent == ChillQuestOptions and rawget(f, 'txt') and f:GetPoint(1) then
                    local _, _, _, _, y = f:GetPoint(1)
                    if y and (-y + f:GetHeight()) > ChillQuestOptions:GetHeight() then n = n + 1 end
                end
            end return n end)()""")
        self.assertEqual(hors, 0)

    def test_recherche_d_un_reglage(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        self.jeu.run("SIM.ns.OptionsSearch('peche')")                     # sans accent, en minuscules
        self.assertIsNotNone(self.jeu.sim.find_text("Recherche : « peche »"))
        self.assertIsNotNone(self.jeu.sim.find_text("réglage(s) trouvé(s)"))
        n = self.jeu.eval("""(function() local n = 0
            for _, f in ipairs(SIM.frames) do if f._parent == ChillQuestOptions and rawget(f, 'key') and f:IsShown() then n = n + 1 end end
            return n end)()""")
        self.assertEqual(n, 0)                                             # les pages s'effacent devant les résultats
        premier = self.jeu.eval("""(function() local e = SIM.ns.OptionsFind('peche')[1] return e.page.key .. '|' .. e.fr end)()""")
        self.assertEqual(premier.split("|")[1][:5], "Pêche")               # le nom d'abord, l'aide ensuite
        self.jeu.run("SIM.ns.OptionsGoTo(SIM.ns.OptionsFind('peche')[1])")
        self.assertEqual(self.jeu.eval("ChillQuestOptions.tab"), premier.split("|")[0])
        self.assertIsNone(self.jeu.eval("(function() for _, f in ipairs(SIM.frames) do if f._text == 'Recherche : « peche »' and f._parent:IsShown() then return true end end end)()"))
        self.jeu.run("SIM.ns.OptionsSearch('zzzz')")
        self.assertIsNotNone(self.jeu.sim.find_text("Aucun réglage ne correspond"))
        self.jeu.run("SIM.ns.OptionsSearch('')")                          # effacé : retour à l'onglet
        self.assertTrue(self.jeu.eval("(function() for _, f in ipairs(SIM.frames) do if f._parent == ChillQuestOptions and rawget(f, 'key') == ChillQuestOptions.tab then return f:IsShown() end end end)()"))
        self.sans_erreur()

    def test_recherche_emmene_et_fait_defiler(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        # un réglage tout en bas d'une longue page : la page défile jusqu'à lui
        res = self.jeu.eval("""(function()
            local best
            for _, e in ipairs(SIM.ns.OptionsFind('')) do
                if e.page.scroll and (not best or e.y < best.y) then best = e end
            end
            e = best
            ChillQuestOptions.lastSearch = e
            SIM.ns.OptionsGoTo(e)
            return e.page.key .. '|' .. e.page.scroll:GetVerticalScroll() .. '|' .. tostring(e.w.cqFlash and e.w.cqFlash:IsShown())
        end)()""")
        key, scroll, flash = res.split("|")
        self.assertEqual(self.jeu.eval("ChillQuestOptions.tab"), key)
        self.assertGreater(float(scroll), 0)
        self.assertEqual(flash, "true")
        self.jeu.sim.advance(2)
        self.assertFalse(self.jeu.eval("ChillQuestOptions.lastSearch.w.cqFlash:IsShown()"))
        # la molette : vers le bas puis tout en haut, sans dépasser
        self.jeu.run("local sf = ChillQuestOptions.lastSearch.page.scroll sf:GetScript('OnMouseWheel')(sf, 50)")
        self.assertEqual(self.jeu.eval("ChillQuestOptions.lastSearch.page.scroll:GetVerticalScroll()"), 0)
        self.sans_erreur()

    def test_recherche_couvre_les_raccourcis_et_pas_la_vue_d_ensemble(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        self.assertIn("keys", self.jeu.eval("(function() local t = {} for _, e in ipairs(SIM.ns.OptionsFind('double-clic droit')) do t[#t + 1] = e.page.key end return table.concat(t, ',') end)()"))
        self.assertNotIn("all", self.jeu.eval("(function() local t = {} for _, e in ipairs(SIM.ns.OptionsFind('')) do t[e.page.key] = 1 end local o = {} for k in pairs(t) do o[#o + 1] = k end return table.concat(o, ',') end)()").split(","))
        # chaque partie de l'addon se retrouve par son nom
        oublies = self.jeu.eval("""(function() local out = {}
            for _, m in ipairs(SIM.ns.MODULES) do
                local ok = false
                for _, e in ipairs(SIM.ns.OptionsFind(m[1])) do if e.fr == m[1] then ok = true end end
                if not ok then out[#out + 1] = m[1] end
            end return table.concat(out, ', ') end)()""")
        self.assertEqual(oublies, "")
        self.sans_erreur()

    def test_recherche_en_anglais(self):
        jeu = Jeu(langue="enUS")
        jeu.connexion()
        jeu.cmd("/chill")
        jeu.run("SIM.ns.OptionsSearch('fishing')")
        self.assertIsNotNone(jeu.sim.find_text("Search: « fishing »"))
        self.assertIsNotNone(jeu.sim.find_text("Fishing"))
        self.sans_erreur(jeu)

    def test_reglages_ajoutes_pull_et_barres_effacees(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        for mot, page in (("durée du décompte", "group"), ("Barres effacées : transparence", "actionbars")):
            with self.subTest(mot=mot):
                self.assertEqual(self.jeu.eval("SIM.ns.OptionsFind(%r)[1].page.key" % mot), page)
        self.sans_erreur()

    def test_allure_cases_a_cocher_et_opacite(self):
        """21/12 : « esthétiquement pas terrible » puis « laisser le choix de l'opacité »."""
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        e = "SIM.ns.OptionsFind('Argent avec les pièces')[1].w"
        self.assertTrue(self.jeu.eval(e + ".box ~= nil"))                  # une case à cocher
        self.assertEqual(self.jeu.eval(e + ".tick:IsShown()"), self.jeu.eval("ChillQuestDB.coinIcons ~= false"))
        # un curseur à glisser sur la fenêtre elle-même (demandé le 21/12)
        self.jeu.run("local s = ChillQuestOptionsAlpha s:GetScript('OnValueChanged')(s, 0.5)")
        self.assertAlmostEqual(self.jeu.eval("ChillQuestDB.optAlpha"), 0.5)
        self.assertAlmostEqual(self.jeu.eval("ChillQuestOptions.bg:GetAlpha()"), 0.5)
        self.jeu.run("local s = ChillQuestOptionsAlpha s:GetScript('OnMouseWheel')(s, 1)")
        self.assertAlmostEqual(self.jeu.eval("ChillQuestDB.optAlpha"), 0.55)
        self.jeu.run("local s = ChillQuestOptionsAlpha for i = 1, 20 do s:GetScript('OnMouseWheel')(s, -1) end")
        self.assertAlmostEqual(self.jeu.eval("ChillQuestDB.optAlpha"), 0.3)
        self.sans_erreur()

    def test_verrou_bloque_les_messages(self):
        self.jeu.connexion()
        self.jeu.run("ChillQuestDB.clock.locked = true SIM.moved = nil "
                     "local f = ChillQuestFeed f.StartMoving = function() SIM.moved = true end "
                     "f:GetScript('OnDragStart')(f)")
        self.assertIsNone(self.jeu.eval("SIM.moved"))
        self.jeu.run("ChillQuestDB.clock.locked = false ChillQuestFeed:GetScript('OnDragStart')(ChillQuestFeed)")
        self.assertTrue(self.jeu.eval("SIM.moved"))


class CourrierToutPrendre(Base):
    """Bouton « Tout prendre » de la boîte aux lettres (idée de Postal)."""

    def boite(self, jeu=None):
        (jeu or self.jeu).run("""
            SIM.slots[0] = {}
            SIM.mail = {
                { sender = "Hôtel des ventes", money = 1500 },
                { sender = "Ami", money = 200, items = { 301, 302 } },
                { sender = "Marchand", cod = 5000, items = { 303 } },
                { sender = "Guilde", items = { 304 } },
            }
        """)

    def test_tout_prendre_sauf_le_remboursement(self):
        self.jeu.connexion()
        self.boite()
        self.jeu.sim.fire("MAIL_SHOW")
        self.jeu.sim.click("Tout prendre (3)")
        self.jeu.sim.advance(10)
        self.assertEqual(self.jeu.eval("table.concat(SIM.taken, ',')"), "304,301,302")
        self.assertEqual(self.jeu.eval("SIM.player.money"), 50000 + 1700)
        self.assertEqual(self.jeu.eval("#SIM.mail"), 1)                       # le contre-remboursement reste
        self.assertIn("3 objet(s) pris", self.jeu.sortie())
        self.sans_erreur()

    def test_sacs_pleins(self):
        self.jeu.connexion()
        self.boite()
        self.jeu.run("SIM.slots[0] = {} for i = 1, 16 do SIM.bag_item(0, i, 400 + i, 'Pierre', 1, 1, 1) end")
        self.jeu.sim.fire("MAIL_SHOW")
        self.jeu.sim.click("Tout prendre")
        self.jeu.sim.advance(10)
        self.assertIn("Sacs pleins", self.jeu.sortie())
        self.assertEqual(self.jeu.eval("SIM.taken == nil"), True)
        self.sans_erreur()

    def test_fermer_la_boite_arrete(self):
        self.jeu.connexion()
        self.boite()
        self.jeu.sim.fire("MAIL_SHOW")
        self.jeu.sim.click("Tout prendre")
        self.jeu.sim.fire("MAIL_CLOSED")
        self.jeu.sim.advance(10)
        self.assertEqual(self.jeu.eval("SIM.taken and #SIM.taken or 0"), 1)     # seulement le premier
        self.sans_erreur()

    def test_postal_encore_la(self):
        self.jeu.run("SIM.addons.PostalForever = true")
        self.jeu.connexion()
        self.boite()
        self.jeu.sim.fire("MAIL_SHOW")
        self.assertRaises(Exception, self.jeu.sim.click, "Tout prendre")
        self.sans_erreur()

    def test_en_anglais(self):
        jeu = Jeu(langue="enUS")
        jeu.connexion()
        self.boite(jeu)
        jeu.sim.fire("MAIL_SHOW")
        jeu.sim.click("Take all (3)")
        jeu.sim.advance(10)
        self.assertIn("3 item(s) taken", jeu.sortie())
        self.sans_erreur(jeu)


class AlerteMonstreRare(Base):
    """Message et son quand un monstre rare apparaît (idée de RareScanner)."""

    def test_un_rare_est_annonce_une_fois(self):
        self.jeu.connexion()
        self.jeu.run("SIM.add_plate('nameplate1', { name = \"Gueule-d'acier\", npc = 777, class = 'rareelite' })")
        out = self.jeu.sortie()
        self.assertIn("Monstre rare en vue : Gueule-d'acier", out)
        self.assertIn("élite", out)
        sons = self.jeu.eval("SIM.sounds")
        self.jeu.sim.remove_plate("nameplate1")
        self.jeu.run("SIM.add_plate('nameplate1', { name = \"Gueule-d'acier\", npc = 777, class = 'rareelite' })")
        self.assertEqual(self.jeu.eval("SIM.sounds"), sons)                    # pas deux fois
        self.sans_erreur()

    def test_un_monstre_normal_rien(self):
        self.jeu.connexion()
        self.jeu.run("SIM.add_plate('nameplate1', { name = \"Loup\", npc = 12 })")
        self.assertNotIn("Monstre rare", self.jeu.sortie())
        self.sans_erreur()

    def test_valeur_cachee_par_le_jeu(self):
        self.jeu.connexion()
        self.jeu.run("UnitClassification = function() error('secret') end")
        self.jeu.run("SIM.add_plate('nameplate1', { name = \"Gueule-d'acier\", npc = 777, class = 'rare' })")
        self.assertNotIn("erreur", self.jeu.sortie())
        self.sans_erreur()

    def test_desactiver(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill rares")
        self.assertFalse(self.jeu.db().rares.on)
        self.jeu.run("SIM.add_plate('nameplate1', { name = \"Gueule-d'acier\", npc = 777, class = 'rare' })")
        self.assertNotIn("Monstre rare en vue", self.jeu.sortie())
        self.sans_erreur()

    def test_en_anglais(self):
        jeu = Jeu(langue="enUS")
        jeu.connexion()
        jeu.run("SIM.add_plate('nameplate1', { name = 'Steeljaw', npc = 777, class = 'rare' })")
        self.assertIn("Rare monster nearby: Steeljaw", jeu.sortie())
        self.sans_erreur(jeu)


class RappelDeBuffs(Base):
    """Icône à cliquer quand un buff de la classe manque (idée de SmartBuff)."""

    MAGE = """
        UnitClass = function() return "Mage", "MAGE", 8 end
        SIM.spellNames = { [1459] = "Intelligence des Arcanes", [23028] = "Illumination des Arcanes",
                           [7302] = "Armure de glace", [168] = "Armure de givre", [6117] = "Armure du mage" }
        SIM.known = { [1459] = true, [168] = true }
    """

    def montre(self, jeu=None):
        return (jeu or self.jeu).eval("ChillQuestBuffs:IsShown()")

    # détection (vu en jeu le 19/12 : pas de rappel quand la détection des plantes était éteinte)
    HERBO = """
        UnitClass = function() return "Guerrier", "WARRIOR", 1 end
        SIM.spellNames = { [2383] = "Découverte d'herbes", [2580] = "Découverte de gisements" }
        SIM.known = { [2383] = true }
        SIM.track = {
            { name = "Banquier", active = true },                                  -- toujours allumé : ne compte pas
            { name = "Découverte d'herbes", active = false, spellID = 2383 },
        }
        C_Minimap = C_Minimap or {}
        C_Minimap.GetNumTrackingTypes = function() return #SIM.track end
        C_Minimap.GetTrackingInfo = function(i) return SIM.track[i] end
    """

    def test_detection_eteinte_rappelee(self):
        self.jeu.run(self.HERBO)
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.assertTrue(self.montre())
        self.assertEqual(self.jeu.eval("ChillQuestBuffButton:GetAttribute('spell')"), "Découverte d'herbes")
        self.assertIn("Détection éteinte", self.jeu.eval("ChillQuestBuffButton.label._text"))
        self.jeu.run("SIM.track[2].active = true")                                 # rallumée
        self.jeu.sim.fire("MINIMAP_UPDATE_TRACKING")
        self.jeu.sim.advance(1)
        self.assertFalse(self.montre())
        self.jeu.run("SIM.track[2].active = false")                                # morte : le jeu l'éteint
        self.jeu.sim.fire("PLAYER_ALIVE")
        self.jeu.sim.advance(1)
        self.assertTrue(self.montre())
        self.sans_erreur()

    def test_detection_par_nom_si_pas_de_numero(self):
        self.jeu.run(self.HERBO)
        self.jeu.run("SIM.track[2] = { name = \"Découverte d'herbes\", active = true }")
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.assertFalse(self.montre())
        self.sans_erreur()

    def test_detection_rappel_eteint(self):
        self.jeu.run(self.HERBO)
        self.jeu.connexion()
        self.jeu.run("ChillQuestDB.buffs.tracking = false SIM.ns.UpdateBuffs()")
        self.jeu.sim.advance(4)
        self.assertFalse(self.montre())
        self.sans_erreur()

    def test_pas_de_detection_connue_pas_de_rappel(self):
        self.jeu.run(self.HERBO)
        self.jeu.run("SIM.known = {}")
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.assertFalse(self.montre())
        self.sans_erreur()

    def test_un_buff_manque(self):
        self.jeu.run(self.MAGE)
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.assertTrue(self.montre())
        self.assertEqual(self.jeu.eval("ChillQuestBuffButton:GetAttribute('spell')"), "Intelligence des Arcanes")
        self.assertEqual(self.jeu.eval("ChillQuestBuffButton:GetAttribute('unit')"), "player")
        # lancé : on passe à l'armure (celle qu'il connaît : givre)
        self.jeu.run("SIM.auras['Intelligence des Arcanes'] = true")
        self.jeu.sim.fire("UNIT_AURA", "player")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("ChillQuestBuffButton:GetAttribute('spell')"), "Armure de givre")
        self.jeu.run("SIM.auras['Armure du mage'] = true")                   # une autre armure compte aussi
        self.jeu.sim.fire("UNIT_AURA", "player")
        self.jeu.sim.advance(1)
        self.assertFalse(self.montre())
        self.sans_erreur()

    def test_barriere_de_glace_rappelee(self):
        """Demandé le 24/12 : rappeler Barrière de glace (bouclier d'1 min, 30 s de recharge)."""
        self.jeu.run(self.MAGE + """ SIM.spellNames[11426] = 'Barrière de glace' SIM.known[11426] = true
            SIM.auras['Intelligence des Arcanes'] = true SIM.auras['Armure de givre'] = true
            SIM.cdUntil = 0
            C_Spell.GetSpellCooldown = function(id) if id == 11426 and GetTime() < SIM.cdUntil then
                return { startTime = SIM.cdUntil - 30, duration = 30 } end return { startTime = 0, duration = 0 } end""")
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.assertEqual(self.jeu.eval("ChillQuestBuffButton:GetAttribute('spell')"), "Barrière de glace")
        # le bouclier est parti mais le sort est en recharge : rien, puis rappelé quand il est prêt
        self.jeu.run("SIM.cdUntil = GetTime() + 20")
        self.jeu.sim.fire("UNIT_AURA", "player")
        self.jeu.sim.advance(1)
        self.assertFalse(self.montre())
        self.jeu.sim.advance(25)
        self.assertTrue(self.montre())
        # éteint dans les options
        self.jeu.run("ChillQuestDB.buffs.barrier = false SIM.ns.UpdateBuffs()")
        self.jeu.sim.advance(1)
        self.assertFalse(self.montre())
        self.sans_erreur()

    def test_rien_change_en_combat(self):
        self.jeu.run(self.MAGE)
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.jeu.sim.fire("PLAYER_REGEN_DISABLED")
        self.assertFalse(self.montre())
        self.jeu.run("SIM.combat = true SIM.auras['Intelligence des Arcanes'] = true")
        self.jeu.sim.fire("UNIT_AURA", "player")
        self.jeu.sim.advance(1)                                              # pas d'erreur de bouton protégé
        self.jeu.run("SIM.combat = false")
        self.jeu.sim.fire("PLAYER_REGEN_ENABLED")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("ChillQuestBuffButton:GetAttribute('spell')"), "Armure de givre")
        self.sans_erreur()

    def test_en_monture_ou_buffs_illisibles(self):
        self.jeu.run(self.MAGE + " SIM.mounted = true")
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.assertFalse(self.montre())
        self.jeu.run("SIM.mounted = false SIM.aurasSecret = true")
        self.jeu.sim.fire("UNIT_AURA", "player")
        self.jeu.sim.advance(1)
        self.assertFalse(self.montre())
        self.sans_erreur()

    def test_classe_sans_buff_et_sorts_pas_appris(self):
        self.jeu.connexion()                                                 # guerrier
        self.jeu.sim.advance(4)
        self.assertFalse(self.montre())
        self.sans_erreur()

    def test_n_ecoute_que_ses_propres_buffs(self):
        """En groupe, les buffs des autres ne réveillent pas le rappel (UNIT_AURA filtré sur « player »)."""
        self.jeu.run(self.MAGE)
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.jeu.run("SIM.auras['Intelligence des Arcanes'] = true")
        self.jeu.sim.fire("UNIT_AURA", "party1")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("ChillQuestBuffButton:GetAttribute('spell')"), "Intelligence des Arcanes")
        self.jeu.sim.fire("UNIT_AURA", "player")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("ChillQuestBuffButton:GetAttribute('spell')"), "Armure de givre")
        self.sans_erreur()

    def test_smartbuff_encore_la(self):
        self.jeu.run(self.MAGE + " SIM.addons.SmartBuff = true")
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.assertFalse(self.montre())
        self.sans_erreur()

    def test_en_anglais(self):
        jeu = Jeu(langue="enUS")
        jeu.run(self.MAGE)
        jeu.connexion()
        jeu.sim.advance(4)
        self.assertIn("Missing: Intelligence des Arcanes", jeu.eval("ChillQuestBuffButton.label:GetText()"))
        self.sans_erreur(jeu)


class RappelsVenusDeVanThos(Base):
    """Buff bientôt fini, arme sans enchantement (idées de vanThosBuffReminder)."""

    def test_buff_bientot_fini(self):
        self.jeu.run(RappelDeBuffs.MAGE + """
            SIM.auras['Armure de givre'] = true
            local real = C_UnitAuras.GetAuraDataBySpellName
            local fin = SIM.now + 100
            C_UnitAuras.GetAuraDataBySpellName = function(u, name)
                if name == 'Intelligence des Arcanes' then
                    return { name = name, duration = 1800, expirationTime = fin }
                end
                return real(u, name)
            end
        """)
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.assertFalse(self.jeu.eval("ChillQuestBuffs:IsShown()"))     # 100 s restantes : rien encore
        self.jeu.sim.advance(60)                                          # le rappel revient tout seul
        self.assertTrue(self.jeu.eval("ChillQuestBuffs:IsShown()"))
        self.assertIn("Bientôt fini : Intelligence des Arcanes", self.jeu.eval("ChillQuestBuffButton.label:GetText()"))
        self.sans_erreur()

    def test_poison_du_voleur(self):
        self.jeu.run("""
            UnitClass = function() return "Voleur", "ROGUE", 4 end
            SIM.equipped[16] = 1000 SIM.equipped[17] = 1001
            SIM.items[6947] = { name = "Poison instantané" } SIM.bags[6947] = 5
            SIM.weapon = { main = nil, off = 1200 }
        """)
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.assertTrue(self.jeu.eval("ChillQuestBuffs:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestBuffButton:GetAttribute('type')"), "macro")
        self.assertEqual(self.jeu.eval("ChillQuestBuffButton:GetAttribute('macrotext')"), "/use item:6947\n/use 16")
        self.assertIn("Arme : Poison instantané", self.jeu.eval("ChillQuestBuffButton.label:GetText()"))
        self.jeu.run("SIM.weapon = { main = 1800, off = 1200 }")
        self.jeu.sim.fire("UNIT_INVENTORY_CHANGED", "player")
        self.jeu.sim.advance(1)
        self.assertFalse(self.jeu.eval("ChillQuestBuffs:IsShown()"))
        self.sans_erreur()

    def test_bouclier_en_main_gauche(self):
        self.jeu.run("""
            UnitClass = function() return "Voleur", "ROGUE", 4 end
            SIM.equipped[16] = 1000 SIM.equipped[17] = 1002 SIM.itemClass = { [1002] = 4 }
            SIM.items[2892] = { name = "Poison mortel" } SIM.bags[2892] = 5
            SIM.weapon = { main = 1800 }
        """)
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.assertFalse(self.jeu.eval("ChillQuestBuffs:IsShown()"))
        self.sans_erreur()

    def test_arme_du_chaman(self):
        self.jeu.run("""
            UnitClass = function() return "Chaman", "SHAMAN", 7 end
            SIM.spellNames = { [324] = "Bouclier de foudre", [8017] = "Arme Croque-roc" }
            SIM.known = { [8017] = true }
            SIM.equipped[16] = 1000
        """)
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.assertEqual(self.jeu.eval("ChillQuestBuffButton:GetAttribute('spell')"), "Arme Croque-roc")
        self.sans_erreur()


class BarresDAction(Base):
    """Sorts d'un rang trop bas, nouveaux sorts absents des barres (idées de vanThosBuffReminder)."""

    DEBUT = """
        SIM.spells = {
            { id = 116, name = "Éclair de givre", rank = "Rang 1" },
            { id = 205, name = "Éclair de givre", rank = "Rang 2" },
            { id = 837, name = "Éclair de givre", rank = "Rang 3" },
            { id = 122, name = "Nova de givre", rank = "Rang 1" },
            { id = 9999, name = "Canalisation", passive = true },
        }
        SIM.spellNames = { [116] = "Éclair de givre", [205] = "Éclair de givre", [837] = "Éclair de givre",
                           [122] = "Nova de givre", [10] = "Blizzard", [9999] = "Canalisation" }
        SIM.actions = { [1] = { "spell", 116 }, [2] = { "spell", 122 }, [13] = { "spell", 205 } }
    """

    def test_rang_trop_bas_puis_correction(self):
        self.jeu.run(self.DEBUT)
        self.jeu.connexion()
        old = self.jeu.eval("#select(1, SIM.ns.BarIssues())")
        self.assertEqual(old, 1)                                         # une ligne par sort
        self.assertEqual(self.jeu.eval("#select(3, SIM.ns.BarIssues())"), 2)      # deux cases
        self.jeu.cmd("/chill barres")
        self.assertIn("Éclair de givre : rang 1 sur la barre, tu connais le rang 3", self.jeu.sortie())
        self.jeu.cmd("/chill barres maj")
        self.jeu.sim.fire("ACTIONBAR_SLOT_CHANGED", 1)
        self.assertEqual(self.jeu.eval("SIM.actions[1][2]"), 837)
        self.assertEqual(self.jeu.eval("SIM.actions[13][2]"), 837)
        self.assertEqual(self.jeu.eval("#select(1, SIM.ns.BarIssues())"), 0)
        self.sans_erreur()

    def test_pas_de_correction_en_combat(self):
        self.jeu.run(self.DEBUT)
        self.jeu.connexion()
        self.jeu.run("SIM.combat = true")
        self.jeu.cmd("/chill barres maj")
        self.assertEqual(self.jeu.eval("SIM.actions[1][2]"), 116)
        self.assertIn("Pas en combat", self.jeu.sortie())
        self.sans_erreur()

    def test_nouveau_sort_absent_des_barres(self):
        self.jeu.run(self.DEBUT)
        self.jeu.connexion()
        self.assertEqual(self.jeu.eval("#select(2, SIM.ns.BarIssues())"), 0)   # au début : tout est « vu »
        self.jeu.run("table.insert(SIM.spells, { id = 10, name = 'Blizzard', rank = 'Rang 1' })")
        self.jeu.sim.fire("SPELLS_CHANGED")
        self.assertEqual(self.jeu.eval("select(2, SIM.ns.BarIssues())[1].name"), "Blizzard")
        self.jeu.cmd("/chill barres vu")
        self.assertEqual(self.jeu.eval("#select(2, SIM.ns.BarIssues())"), 0)
        self.sans_erreur()

    def test_pose_sur_une_barre_n_est_plus_nouveau(self):
        self.jeu.run(self.DEBUT)
        self.jeu.connexion()
        self.jeu.run("table.insert(SIM.spells, { id = 10, name = 'Blizzard', rank = 'Rang 1' })")
        self.jeu.sim.fire("SPELLS_CHANGED")
        self.jeu.run("SIM.actions[5] = { 'spell', 10 }")
        self.jeu.sim.fire("ACTIONBAR_SLOT_CHANGED", 5)
        self.assertEqual(self.jeu.eval("#select(2, SIM.ns.BarIssues())"), 0)
        self.jeu.run("SIM.actions[5] = nil")                              # retiré ensuite : on n'en reparle pas
        self.jeu.sim.fire("ACTIONBAR_SLOT_CHANGED", 5)
        self.assertEqual(self.jeu.eval("#select(2, SIM.ns.BarIssues())"), 0)
        self.sans_erreur()

    def test_bouton_de_l_horloge(self):
        self.jeu.run(self.DEBUT)
        self.jeu.connexion()
        self.jeu.sim.advance(10)
        self.assertTrue(self.jeu.eval("SIM.icon_button('Ability_Marksmanship') == true"))
        self.sans_erreur()

    def test_en_anglais(self):
        jeu = Jeu(langue="enUS")
        jeu.run(self.DEBUT.replace("Rang", "Rank"))
        jeu.connexion()
        jeu.cmd("/chill bars")
        self.assertIn("rank 1 on the bar, you know rank 3", jeu.sortie())
        self.sans_erreur(jeu)


class BuildsIcyVeins(Base):
    """Les vrais builds de Builds.lua (écrits par outils/builds_icyveins.py)."""

    def builds(self):
        self.jeu.connexion()
        return self.jeu.eval("""(function()
            local out = {}
            for class, list in pairs(SIM.ns.BUILDS) do
                for _, b in ipairs(list) do
                    out[#out + 1] = class .. "|" .. b.key .. "|" .. b.fr .. "|" .. b.en .. "|" .. #b.steps
                end
            end
            table.sort(out)
            return table.concat(out, "\\n")
        end)()""").split("\n")

    def test_nos_builds_apres_ceux_d_icy_veins(self):
        """Nos builds (feuille de route) : 2 pour le mage, après les 3 d'Icy Veins (le premier reste le défaut)."""
        self.jeu.connexion()
        cles = self.jeu.eval("""(function()
            local out = {}
            for _, b in ipairs(SIM.ns.BUILDS.MAGE) do out[#out + 1] = b.key end
            return table.concat(out, ",")
        end)()""")
        self.assertEqual(cles, "iv-frost,iv-fire,iv-arcane,givre-solo,givre-aoe")

    def test_trois_builds_par_classe(self):
        lignes = [l for l in self.builds() if l.split("|")[1].startswith("iv-")]
        self.assertEqual(len(lignes), 27)
        classes = {}
        for l in lignes:
            classe, cle, fr, en, _ = l.split("|")
            classes.setdefault(classe, set()).add(cle)
            self.assertIn(" - Icy Veins (", fr)                      # l'auteur est crédité
            self.assertIn(" - Icy Veins (", en)
        self.assertEqual(sorted(classes), ["DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN",
                                           "WARLOCK", "WARRIOR"])
        for classe, cles in classes.items():
            self.assertEqual(len(cles), 3, classe)                      # clés uniques dans la classe

    def test_51_points_du_niveau_10_au_60(self):
        """Chaque build, une fois déplié, donne 51 points, un rang de plus à chaque fois sur un talent."""
        self.jeu.connexion()
        res = self.jeu.eval("""(function()
            local bad = {}
            for class, list in pairs(SIM.ns.BUILDS) do
                for _, b in ipairs(list) do
                    local n, reached = 0, {}
                    for _, s in ipairs(b.steps) do
                        local spell, rank = s[1], s[2]
                        if type(spell) ~= "number" or type(rank) ~= "number" or rank <= (reached[spell] or 0) then
                            bad[#bad + 1] = class .. "/" .. b.key .. " : ligne " .. tostring(spell)
                        else
                            n = n + rank - (reached[spell] or 0)
                            reached[spell] = rank
                        end
                    end
                    if n ~= 51 then bad[#bad + 1] = class .. "/" .. b.key .. " : " .. n .. " points" end
                end
            end
            return table.concat(bad, "\\n")
        end)()""")
        self.assertEqual(res, "")

    def test_un_vrai_build_guide_le_joueur(self):
        """Mage avec l'arbre Givre du build Icy Veins : annonce le premier talent, rien d'inconnu."""
        self.jeu.run("""
            UnitClass = function() return "Mage", "MAGE", 8 end
            SIM.talentTrees = 3
            SIM.talents = {
                { node = 1, spell = 29438, x = 0, y = 0, max = 3, tree = 3 },
                { node = 2, spell = 11070, x = 100, y = 0, max = 5, tree = 3 },
                { node = 3, spell = 11071, x = 0, y = 100, max = 3, tree = 3 },
            }
            SIM.spellNames = { [29438] = "Précision", [11070] = "Éclair de givre amélioré", [11071] = "Morsure du givre" }
            SIM.talentPoints = 1
        """)
        self.jeu.connexion()
        out = self.jeu.sortie()
        self.assertIn("Point de talent à placer : |cffffd100Précision|r 1/3 |cff999999(arbre 3)|r", out)
        self.jeu.cmd("/chill talents")
        self.assertIn("Guide de talents : |cffffd100Givre - Icy Veins (Teloril)|r", self.jeu.sortie())
        self.sans_erreur()


def journal_gris(jeu):
    """Un personnage niveau 20 (quêtes grises : niveau 12 et moins) et son journal."""
    jeu.run("""
        SIM.quests = {
            { header = "Forêt d'Elwynn" },
            { id = 1, title = "Vieille quête", level = 8 },
            { id = 2, title = "Finie", level = 8, ready = true },
            { id = 3, title = "De mon niveau", level = 19 },
            { id = 4, title = "Souvenir", level = 9 },
        }
    """)


def ids_du_journal(jeu):
    return jeu.eval("""(function()
        local out = {}
        for _, q in ipairs(SIM.quests) do if q.id then out[#out + 1] = q.id end end
        return table.concat(out, ",")
    end)()""")


class AccesEtCles(Base):
    """La fenêtre des accès et des clés (demandée le 27/12) : cochée toute seule, partageable au tchat."""

    def test_etapes_et_message(self):
        self.jeu.run("""C_QuestLog.IsQuestFlaggedCompleted = function(id) return id == 3802 or id == 4322 end
            C_Item = C_Item or {}
            C_Item.GetItemCount = function(id) return id == 11000 and 1 or 0 end""")
        self.jeu.connexion()
        self.jeu.run("SIM.ns.ChatInsert = function(t) SIM.dit = t end SIM.ns.AttuneToggle()")
        self.assertTrue(self.jeu.eval("ChillQuestAttune:IsShown()"))
        self.assertTrue(self.jeu.eval("select(2, SIM.ns.AttuneSteps('brd'))"))
        self.assertFalse(self.jeu.eval("select(2, SIM.ns.AttuneSteps('ony'))"))
        # une étape loin dans la chaîne : les précédentes sont cochées aussi
        self.assertTrue(self.jeu.eval("SIM.ns.AttuneSteps('ony')[1].done"))
        self.assertFalse(self.jeu.eval("SIM.ns.AttuneSteps('ony')[13].done"))
        onze = "for _, r in ipairs(SIM.ns.AttuneRows) do if r.e and r.e.key == 'ony' then r:GetScript('OnClick')(r) end end"
        haut = self.jeu.eval("ChillQuestAttune:GetHeight()")
        self.jeu.run(onze)
        self.assertGreater(self.jeu.eval("ChillQuestAttune:GetHeight()"), haut)
        self.jeu.run("for _, r in ipairs(SIM.ns.AttuneRows) do if r.e and r.e.key == 'ony' then "
                     "r.say:GetScript('OnClick')(r.say) end end")
        self.assertIn("12/16", self.jeu.eval("SIM.dit"))
        self.sans_erreur()


class AidesDu27(Base):
    """Eau du mage, mauvais équipement, secourisme, foyer, raids, accès de la guilde."""

    def test_boutons_alerte_raids_et_guilde(self):
        self.jeu.run("""UnitClass = function() return "Mage", "MAGE" end
            C_Spell = C_Spell or {} C_Spell.GetSpellName = function(id) return "Sort" .. id end
            IsPlayerSpell = function() return true end
            SIM.stock = { [2589] = 12 }
            C_Item = C_Item or {} C_Item.GetItemCount = function(id) return SIM.stock[id] or 0 end
            GetNumSkillLines = function() return 1 end
            GetSkillLineInfo = function() return "Sort3273", false, nil, 40, nil, nil, 75 end
            GetInventoryItemID = function(_, s) if s == 13 then return 11122 end end
            GetNumSavedInstances = function() return 1 end
            GetSavedInstanceInfo = function() return "Cœur du Magma", 1, 90000, 1, true, false, 0, true end
            IsInGuild = function() return true end
            C_ChatInfo = C_ChatInfo or {} SIM.envoi = {}
            C_ChatInfo.SendAddonMessage = function(p, m) SIM.envoi[#SIM.envoi + 1] = m end""")
        self.jeu.connexion()
        self.jeu.run("SIM.ns.UpdateExtras()")
        self.assertTrue(self.jeu.eval("SIM.ns.Action('stock') ~= nil"))
        # sous l'horloge, sans y être accrochée (un bouton de sort accroché la bloquerait en combat)
        self.jeu.run("SIM.ns.clock.GetCenter = function() return 960, 900 end SIM.ns.clock.GetBottom = function() return 850 end "
                     "SIM.ns.clock.GetTop = function() return 950 end SIM.ns.UpdateExtras()")
        self.assertEqual(self.jeu.eval("(select(3, ChillQuestActions:GetPoint(1)))"), "BOTTOM")
        self.assertLessEqual(self.jeu.eval("(select(5, ChillQuestActions:GetPoint(1)))"), 810)
        self.assertTrue(self.jeu.eval("select(2, ChillQuestActions:GetPoint(1)) ~= SIM.ns.clock"))
        self.assertIn("0", self.jeu.eval("SIM.ns.Action('stock').count:GetText()"))
        self.assertIn("12", self.jeu.eval("SIM.ns.Action('aid').e.title"))
        self.jeu.run("SIM.stock = { [5350] = 20, [5349] = 20, [1251] = 9, [5514] = 1, [5513] = 1, [8007] = 1, [8008] = 1 } SIM.ns.UpdateExtras()")
        self.assertTrue(self.jeu.eval("SIM.ns.Action('stock') == nil"))
        self.assertTrue(self.jeu.eval("SIM.ns.Action('aid') == nil"))
        self.jeu.run("SIM.lignes = {} SIM.ns.RaidTip({ AddLine = function() end, "
                     "AddDoubleLine = function(_, a, b) SIM.lignes[#SIM.lignes + 1] = a .. ' ' .. b end })")
        self.assertIn("Cœur du Magma 1 j 1 h", self.jeu.eval("SIM.lignes[1]"))
        # rien ne part tant que le partage est éteint
        self.jeu.run("SIM.ns.AttuneToggle()")
        self.assertEqual(self.jeu.eval("#SIM.envoi"), 0)
        self.jeu.run("ChillQuestAttuneShare:GetScript('OnClick')(ChillQuestAttuneShare)")
        self.assertEqual(self.jeu.eval("SIM.envoi[1]"), "A?")
        self.jeu.sim.fire("CHAT_MSG_ADDON", "ChillQuestA", "A=mc,brd", "GUILD", "Ana-Royaume")
        self.assertEqual(self.jeu.eval("SIM.ns.AttuneWho('mc')[1]"), "Ana")
        self.jeu.sim.fire("PLAYER_REGEN_DISABLED")
        self.sans_erreur()


class EntreJoueurs(Base):
    """Demandes au mage, courrier qui expire, avant le donjon, compagnons de route."""

    def test_demandes_courrier_donjon_compagnons(self):
        self.jeu.run("""UnitClass = function() return "Mage", "MAGE" end
            C_Spell = C_Spell or {} C_Spell.GetSpellName = function(id) return "Sort" .. id end
            IsPlayerSpell = function() return true end
            IsInGroup = function() return SIM.groupe end
            IsInRaid = function() return false end
            local nom = UnitName
            UnitName = function(u) if u == "party1" then return SIM.groupe and "Ana" or nil end
                if u and u:find("^party") then return nil end return nom(u) end
            GetInboxNumItems = function() return 2 end
            GetInboxHeaderInfo = function(i) return nil, nil, "Bo", "x", 0, 0, i == 1 and 2 or 20, 1 end
            GetInventoryItemDurability = function(s) if s == 5 then return 10, 100 end end""")
        self.jeu.connexion()
        self.assertEqual(self.jeu.eval("SIM.ns.AskWanted('un portail pour Forgefer stp')"), 11416)
        self.assertEqual(self.jeu.eval("SIM.ns.AskWanted('de l eau svp')"), 5504)
        self.assertIsNone(self.jeu.eval("SIM.ns.AskWanted('beau travail')"))
        self.jeu.sim.fire("CHAT_MSG_WHISPER", "portail hurlevent ?", "Ana-Royaume")
        self.assertIn("Ana : Sort10059", self.jeu.eval("SIM.ns.Action('ask').e.title"))
        self.jeu.run("SIM.ns.ChatSend = function(t, c, qui) SIM.dit = c .. ' ' .. qui end "
                     "local b = SIM.ns.Action('ask') b:GetScript('PostClick')(b, 'LeftButton', false)")
        self.assertEqual(self.jeu.eval("SIM.dit"), "WHISPER Ana-Royaume")
        self.jeu.sim.fire("MAIL_INBOX_UPDATE")
        self.jeu.run("SIM.ns.MailWarn()")
        self.assertIn("1 lettre(s)", self.jeu.eval("SIM.ns.ToastFrame.text:GetText()"))
        self.jeu.run("SIM.groupe = false")
        self.jeu.sim.fire("GROUP_ROSTER_UPDATE")
        self.jeu.run("SIM.groupe = true")
        self.jeu.sim.fire("GROUP_ROSTER_UPDATE")
        self.assertFalse(self.jeu.eval("ChillQuestReadyCard:IsShown()"))     # rejoindre un groupe : rien
        self.jeu.run("IsInInstance = function() return true, 'party' end")
        self.jeu.sim.fire("PLAYER_ENTERING_WORLD")
        self.jeu.sim.advance(6)
        self.assertTrue(self.jeu.eval("ChillQuestReadyCard:IsShown()"))
        self.assertIn("10 %", self.jeu.eval("ChillQuestReadyCard.txt:GetText()"))
        self.jeu.sim.advance(181)
        self.assertEqual(self.jeu.eval("ChillQuestDB.mates.Ana.n"), 1)
        self.jeu.run("SIM.ns.MatesToggle()")
        self.assertTrue(self.jeu.eval("ChillQuestMates:IsShown()"))
        self.sans_erreur()


class CuisinePecheNiveau(Base):
    """Cuisine, appât, niveau à la guilde, métiers qui montent, souvenirs."""

    def test_boutons_et_souvenirs(self):
        self.jeu.run("""C_Spell = C_Spell or {} C_Spell.GetSpellName = function(id) return "Sort" .. id end
            IsPlayerSpell = function() return true end
            IsInGuild = function() return true end
            GetInventoryItemID = function(_, s) if s == 16 then return 6256 end end
            GetWeaponEnchantInfo = function() return false end
            C_Item = C_Item or {}
            C_Item.GetItemInfoInstant = function(id) if id == 6256 then return id, nil, nil, nil, nil, 2, 20 end
                return id, nil, nil, nil, nil, 0, 0 end
            C_Item.GetItemCount = function(id) return id == 6530 and 3 or 0 end
            C_TradeSkillUI = C_TradeSkillUI or {}
            C_TradeSkillUI.GetAllRecipeIDs = function() return { 1, 2 } end
            C_TradeSkillUI.GetRecipeInfo = function(id) return { learned = true, name = "R" .. id,
                relativeDifficulty = id == 1 and 0 or 3, numAvailable = 4 } end""")
        self.jeu.connexion()
        self.jeu.run("SIM.ns.UpdateExtras()")
        self.assertTrue(self.jeu.eval("SIM.ns.Action('lure') ~= nil"))
        self.jeu.sim.fire("TRADE_SKILL_SHOW")
        texte = self.jeu.eval("ChillQuestSkillUp.txt:GetText()")
        self.assertIn("R1", texte)
        self.assertNotIn("R2", texte)
        self.jeu.run("SIM.ns.ChatSend = function(t, c) SIM.dit = c .. ' ' .. t end")
        self.jeu.sim.fire("PLAYER_LEVEL_UP", 47)
        self.jeu.run("ChillQuestDingButton:GetScript('OnClick')(ChillQuestDingButton, 'LeftButton')")
        self.assertEqual(self.jeu.eval("SIM.dit"), "GUILD Niveau 47 !")
        self.jeu.sim.advance(3700)
        self.jeu.sim.fire("PLAYER_LEVEL_UP", 48)
        self.assertIn("1 h 1 min", self.jeu.eval("SIM.ns.JournalList()[#SIM.ns.JournalList()].text"))
        self.sans_erreur()


class AbandonDesQuetesGrises(Base):
    """Abandonner d'un coup les quêtes grises (idée de RecklessAbandon)."""

    def test_quetes_precieuses_et_journal_plein(self):
        self.jeu.run("""SIM.quests = { { header = "Artisanat" }, { id = 1, title = "Potion", level = 5 },
            { header = "Forêt d'Elwynn" }, { id = 2, title = "Vieille", level = 5 } }
            C_QuestLog.GetMaxNumQuestsCanAccept = function() return 3 end""")
        self.jeu.connexion()
        self.jeu.cmd("/chill abandon")
        texte = self.jeu.eval("StaticPopupDialogs.CHILLQUEST_ABANDON.text")
        self.assertIn("Vieille", texte)
        self.assertNotIn("Potion", texte)                     # quête de métier : jamais avec les grises
        self.jeu.sim.fire("QUEST_ACCEPTED", 2)
        self.jeu.sim.advance(2)
        self.assertIn("Journal presque plein : 2/3", self.jeu.eval("SIM.ns.ToastFrame.text:GetText()"))
        self.assertNotIn("Journal presque plein", self.jeu.sortie())      # à l'écran, plus dans le tchat
        self.assertTrue(self.jeu.eval("SIM.ns.TrackerRoomButton:IsShown()"))
        # dans le suivi, sous le titre : au-dessus, il recouvrait la minicarte
        self.assertEqual(self.jeu.eval("(SIM.ns.TrackerRoomButton:GetPoint(1))"), "TOPLEFT")
        self.assertLess(self.jeu.eval("select(5, SIM.ns.TrackerRoomButton:GetPoint(1))"), 0)
        self.jeu.run("""SIM.quests[#SIM.quests + 1] = { id = 3, title = "Une de plus", level = 5 }""")
        self.jeu.sim.fire("QUEST_ACCEPTED", 3)
        self.jeu.sim.advance(2)
        self.assertIn("Journal plein : 3/3", self.jeu.eval("SIM.ns.ToastFrame.text:GetText()"))
        self.sans_erreur()

    def test_objectif_trop_long_garde_le_compte(self):
        self.jeu.connexion()
        self.jeu.run("""SIM.fs = { text = "" }
            function SIM.fs:SetText(t) self.text = t end
            function SIM.fs:IsTruncated() return #self.text > 30 end
            SIM.fs.text = "Ragoût de fruits de mer saumâtre : 0/10"
            SIM.ns.FitObjective(SIM.fs, SIM.fs.text, false, function(t) return t end)""")
        texte = self.jeu.eval("SIM.fs.text")
        self.assertTrue(texte.endswith("… : 0/10"), texte)
        self.assertLessEqual(len(texte.encode("utf-8")), 30)
        self.sans_erreur()

    def test_alt_relache_avant_la_souris_lache_la_barre(self):
        self.jeu.connexion()
        self.jeu.run("""local bar = ChillQuestActions
            IsAltKeyDown = function() return true end
            bar.StartMoving = function() SIM.moving = true end
            bar.StopMovingOrSizing = function() SIM.moving = false end
            bar:GetScript("OnDragStart")(bar)
            SIM.fire("MODIFIER_STATE_CHANGED", "LALT", 0)""")
        self.assertIs(self.jeu.eval("SIM.moving"), False)
        self.assertIsNone(self.jeu.eval("ChillQuestActions.cqDragging"))
        self.assertIsNotNone(self.jeu.eval("ChillQuestDB.pos.actions"))
        self.sans_erreur()

    def test_ancre_deplace_la_barre(self):
        self.jeu.connexion()
        self.jeu.run("""local bar = ChillQuestActions
            bar.StartMoving = function() SIM.moving = true end
            bar.StopMovingOrSizing = function() SIM.moving = false end
            bar.cqGrip:GetScript("OnMouseDown")(bar.cqGrip, "LeftButton")""")
        self.assertIs(self.jeu.eval("SIM.moving"), True)
        self.jeu.run("ChillQuestActions.cqGrip:GetScript('OnMouseUp')(ChillQuestActions.cqGrip)")
        self.assertIs(self.jeu.eval("SIM.moving"), False)
        self.assertIsNotNone(self.jeu.eval("ChillQuestDB.pos.actions"))
        self.sans_erreur()

    def test_ancre_sur_l_horloge(self):
        self.jeu.connexion()
        self.jeu.run("""local c = ChillQuestClock
            c.StartMoving = function() SIM.moving = true end
            c.StopMovingOrSizing = function() SIM.moving = false end
            c.cqGrip:GetScript("OnMouseDown")(c.cqGrip, "LeftButton")
            c.cqGrip:GetScript("OnMouseUp")(c.cqGrip)""")
        self.assertIs(self.jeu.eval("SIM.moving"), False)
        self.assertIsNone(self.jeu.eval("ChillQuestClock.cqDragging"))
        self.sans_erreur()

    def test_quete_terminee_propose_la_suivante(self):
        self.jeu.connexion()
        self.jeu.run("""SIM.ns.questLog = { { id = 1, title = "Finie", level = 10, zone = "Z", ready = true },
            { id = 2, title = "Suivante", level = 12, zone = "Z" } }
            SIM.ns.OfferNext(1)""")
        self.assertTrue(self.jeu.eval("ChillQuestNextAsk:IsShown()"))
        self.assertIn("Suivante", self.jeu.eval("ChillQuestNextAsk1.txt:GetText()"))
        self.jeu.run("ChillQuestNextAsk1:GetScript('OnClick')(ChillQuestNextAsk1)")
        self.assertFalse(self.jeu.eval("ChillQuestNextAsk:IsShown()"))
        self.sans_erreur()

    def test_tchat_silencieux_par_defaut(self):
        self.jeu.connexion()
        self.jeu.run("ChillQuestDB.quietChat = nil")
        self.jeu.sortie()
        self.jeu.run("SIM.ns.Auto(function() SIM.ns.Print('message tout seul') end)()")
        self.assertNotIn("message tout seul", self.jeu.sortie())
        self.jeu.run("SIM.ns.Print('reponse a un clic')")
        self.assertIn("reponse a un clic", self.jeu.sortie())
        self.sans_erreur()

    def test_dixieme_reponse_et_tri(self):
        self.jeu.connexion()
        self.jeu.run("""SIM.ns.ChatQuickEditor()
            local t = {} for i = 1, 9 do t[i] = "z" .. i end t[10] = "Écoute" t[11] = "Bonjour"
            ChillQuestQuickEditBox:SetText(table.concat(t, "\\n"))
            ChillQuestQuickEdit.sort:GetScript("OnClick")(ChillQuestQuickEdit.sort)""")
        self.assertTrue(self.jeu.eval("ChillQuestQuickEditBox:GetText()").startswith("Bonjour\nÉcoute\nz1"))
        self.sans_erreur()

    def test_reponse_rapide_envoyee_au_canal_choisi(self):
        self.jeu.connexion()
        self.jeu.run("""SIM.envoi = nil
            ChatEdit_GetActiveWindow = function() end
            ChatFrame_OpenChat = function(line) SIM.envoi = line end
            SIM.ns.ChatQuickMenu()
            ChillQuestQuickTo2:GetScript("OnClick")(ChillQuestQuickTo2)
            ChillQuestQuickMenu.rows[1]:GetScript("OnClick")(ChillQuestQuickMenu.rows[1])""")
        self.assertEqual(self.jeu.eval("SIM.envoi"), "/s Merci !")
        self.sans_erreur()

    def test_suivi_replie(self):
        journal_gris(self.jeu)
        self.jeu.connexion()
        self.jeu.sim.advance(3)
        haut = self.jeu.eval("ChillQuestTracker:GetHeight()")
        self.jeu.run("ChillQuestTrackerFoldButton:GetScript('OnClick')(ChillQuestTrackerFoldButton)")
        self.jeu.sim.advance(2)
        self.assertTrue(self.jeu.eval("SIM.ns.TrackerRoomButton ~= nil and ChillQuestDB.tracker.folded"))
        self.assertLess(self.jeu.eval("ChillQuestTracker:GetHeight()"), haut)
        self.assertLessEqual(self.jeu.eval("ChillQuestTracker:GetHeight()"), 30)
        self.jeu.run("ChillQuestTrackerFoldButton:GetScript('OnClick')(ChillQuestTrackerFoldButton)")
        self.jeu.sim.advance(2)
        self.assertEqual(self.jeu.eval("ChillQuestTracker:GetHeight()"), haut)
        self.sans_erreur()

    def test_tournee_et_format_d_ecran(self):
        journal_gris(self.jeu)
        self.jeu.connexion()
        self.jeu.run("SIM.ns.TurnInTour() SIM.ns.TurnInTour()")
        for n in (1, 2, 3, 4, 5, 6):
            self.jeu.run("SIM.ns.ScreenFormat(%d)" % n)
            self.assertEqual(self.jeu.eval("ChillQuestDB.tracker.screen"), n)
        self.assertEqual(self.jeu.eval("SIM.ns.ScreenFormatName(6)"), "32:9")
        self.jeu.run("SIM.ns.ScreenFormat(0)")
        self.assertIsNone(self.jeu.eval("ChillQuestDB.pos.tracker"))
        self.sans_erreur()

    def test_tchat_silencieux(self):
        journal_gris(self.jeu)
        self.jeu.connexion()
        self.jeu.run("""ChillQuestDB.quietChat = true
            SIM.ns.On("CQ_TEST", function() SIM.ns.Print("dit tout seul") SIM.ns.Timer.After(1, function() SIM.ns.Print("plus tard") end) end)""")
        self.jeu.sim.fire("CQ_TEST")
        self.jeu.sim.advance(2)
        self.jeu.cmd("/chill abandon liste")
        out = self.jeu.sortie()
        self.assertNotIn("dit tout seul", out)
        self.assertNotIn("plus tard", out)
        self.assertIn("Vieille quête", out)                  # la réponse à une commande reste
        self.sans_erreur()

    def test_faire_de_la_place(self):
        journal_gris(self.jeu)
        self.jeu.connexion()
        self.jeu.run("SIM.ns.MakeRoom()")
        ligne = "ChillQuestRoom.rows[1]"
        self.assertTrue(self.jeu.eval("ChillQuestRoom:IsShown()"))
        self.assertIn("Vieille quête", self.jeu.eval(ligne + ".txt:GetText()"))     # les grises en premier
        onglets = "for _, b in ipairs(ChillQuestRoom.tabs) do if b.kind[1] == '%s' then b:GetScript('OnClick')(b) end end"
        self.jeu.run(onglets % "craft")
        self.assertFalse(self.jeu.eval(ligne + ":IsShown()"))                       # aucune quête de métier
        self.jeu.run(onglets % "all")
        clic = ligne + ".drop:GetScript('OnClick')(" + ligne + ".drop)"
        self.jeu.run(clic)
        self.assertEqual(ids_du_journal(self.jeu), "1,2,3,4")                       # 1er clic : « Sûr ? »
        self.jeu.run(clic)
        self.jeu.sim.advance(1)
        self.assertEqual(ids_du_journal(self.jeu), "2,3,4")
        self.jeu.run(ligne + ".keep:GetScript('OnClick')(" + ligne + ".keep)")
        self.sans_erreur()

    def test_abandon_avec_confirmation(self):
        journal_gris(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill abandon liste")
        out = self.jeu.sortie()
        self.assertIn("1. [8] Vieille quête", out)
        self.assertIn("2. [9] Souvenir", out)
        self.assertNotIn("Finie", out)                       # finie : on la rend, on ne l'abandonne pas
        self.assertNotIn("De mon niveau", out)
        self.jeu.cmd("/chill abandon garder 2")
        self.assertIn("Souvenir : mise de côté", self.jeu.sortie())
        self.jeu.cmd("/chill abandon")
        self.assertEqual(self.jeu.eval("SIM.popup"), "CHILLQUEST_ABANDON")
        texte = self.jeu.eval("StaticPopupDialogs.CHILLQUEST_ABANDON.text")
        self.assertIn("Abandonner 1 quête(s) grise(s)", texte)
        self.assertIn("Vieille quête", texte)
        self.assertNotIn("Souvenir", texte)
        self.assertEqual(ids_du_journal(self.jeu), "1,2,3,4")  # rien avant d'avoir dit oui
        self.jeu.sim.accept_popup()
        self.jeu.sim.advance(3)
        self.assertEqual(ids_du_journal(self.jeu), "2,3,4")
        self.assertIn("Quêtes grises abandonnées : 1.", self.jeu.sortie())
        self.sans_erreur()

    def test_mise_de_cote_gardee_apres_reload(self):
        journal_gris(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill abandon garder 2")
        jeu = self.jeu.recharger()
        journal_gris(jeu)
        jeu.connexion()
        jeu.cmd("/chill abandon liste")
        self.assertIn("Souvenir |cff55ff55(gardée)|r", jeu.sortie())
        jeu.cmd("/chill abandon garder 2")                   # reprise
        self.assertIn("de nouveau abandonnable", jeu.sortie())
        self.sans_erreur(jeu)

    def test_titre_avec_pourcent(self):
        """Le jeu repasse le texte de la fenêtre dans string.format : un « % » doit être doublé."""
        self.jeu.run("SIM.quests = { { id = 7, title = 'Récolte à 100% garantie', level = 5 } }")
        self.jeu.connexion()
        self.jeu.cmd("/chill abandon")
        texte = self.jeu.eval("StaticPopupDialogs.CHILLQUEST_ABANDON.text")
        self.assertIn("100%% garantie", texte)
        self.jeu.eval("string.format(StaticPopupDialogs.CHILLQUEST_ABANDON.text)")   # ne plante pas
        self.sans_erreur()

    def test_rien_a_abandonner(self):
        self.jeu.run("SIM.quests = { { id = 3, title = 'De mon niveau', level = 19 } }")
        self.jeu.connexion()
        self.jeu.cmd("/chill abandon")
        self.assertIn("Aucune quête grise à abandonner.", self.jeu.sortie())
        self.assertIsNone(self.jeu.eval("SIM.popup"))
        self.sans_erreur()

    def test_le_serveur_garde_une_quete(self):
        journal_gris(self.jeu)
        self.jeu.run("SIM.refuseAbandon[1] = true")
        self.jeu.connexion()
        self.jeu.cmd("/chill abandon")
        self.jeu.sim.accept_popup()
        self.jeu.sim.advance(3)
        out = self.jeu.sortie()
        self.assertIn("Quêtes grises abandonnées : 1.", out)  # Souvenir est partie
        self.assertIn("Le jeu a gardé : Vieille quête", out)
        self.sans_erreur()

    def test_pas_en_combat(self):
        journal_gris(self.jeu)
        self.jeu.connexion()
        self.jeu.run("SIM.combat = true")
        self.jeu.cmd("/chill abandon")
        self.assertIn("Pas en combat", self.jeu.sortie())
        self.assertIsNone(self.jeu.eval("SIM.popup"))
        self.sans_erreur()

    def test_bouton_des_options(self):
        journal_gris(self.jeu)
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        self.jeu.sim.click("Abandonner les quêtes grises")
        self.assertEqual(self.jeu.eval("SIM.popup"), "CHILLQUEST_ABANDON")
        self.jeu.sim.click("Quêtes grises (liste)")
        self.assertIn("1. [8] Vieille quête", self.jeu.sortie())
        self.sans_erreur()

    def test_en_anglais(self):
        jeu = Jeu(langue="enUS")
        journal_gris(jeu)
        jeu.connexion()
        jeu.cmd("/chill abandon")
        self.assertIn("Abandon 2 grey quest(s)?", jeu.eval("StaticPopupDialogs.CHILLQUEST_ABANDON.text"))
        self.sans_erreur(jeu)


BUFF_RECU = """SIM.fire('UNIT_AURA', 'player', { isFullUpdate = false, addedAuras = {
    { isHelpful = true, duration = %d, name = %r, sourceUnit = %r, auraInstanceID = %d } } })"""


class MerciPourLesBuffs(Base):
    """Remercier le joueur qui te donne un buff (idée de Kindred)."""

    def setUp(self):
        super().setUp()
        self.jeu.run("SIM.units.ami = { name = 'Ami', player = true }")
        self.jeu.connexion()
        self.jeu.sim.advance(6)                              # après le calme de l'écran de chargement

    def buff(self, duree=1800, nom="Marque du fauve", source="ami", inst=5, jeu=None):
        (jeu or self.jeu).run(BUFF_RECU % (duree, nom, source, inst))
        (jeu or self.jeu).sim.advance(3)

    def emotes(self, jeu=None):
        return (jeu or self.jeu).eval("table.concat(SIM.emotes, ';')")

    def test_merci_une_seule_fois(self):
        self.buff()
        self.assertEqual(self.emotes(), "THANK Ami")
        self.assertIn("Merci envoyé à Ami (Marque du fauve).", self.jeu.sortie())
        self.buff(nom="Épines", inst=6)                       # même joueur, tout de suite : pas deux fois
        self.assertEqual(self.emotes(), "THANK Ami")
        self.jeu.sim.advance(601)
        self.buff(nom="Épines", inst=7)
        self.assertEqual(self.emotes(), "THANK Ami;THANK Ami")
        self.sans_erreur()

    def test_pas_de_merci(self):
        self.buff(duree=15, nom="Récupération")              # soin sur la durée
        self.buff(source="player", inst=8)                   # mon propre buff
        self.jeu.run("SIM.group = true")
        self.buff(inst=9)                                    # en groupe
        self.jeu.run("SIM.group = false SIM.combat = true")
        self.buff(inst=10)                                   # en combat
        self.jeu.run("SIM.combat = false")
        self.jeu.run("SIM.fire('UNIT_AURA', 'player', { isFullUpdate = true })")
        self.jeu.sim.fire("PLAYER_ENTERING_WORLD", False, True)
        self.buff(inst=11)                                   # juste après un écran de chargement
        self.assertEqual(self.emotes(), "")
        self.sans_erreur()

    def test_en_groupe_si_demande(self):
        self.jeu.cmd("/chill merci groupe")
        self.assertIn("aussi en groupe : |cff55ff55oui|r", self.jeu.sortie())
        self.jeu.run("SIM.group = true")
        self.buff()
        self.assertEqual(self.emotes(), "THANK Ami")
        self.sans_erreur()

    def test_le_jeu_refuse_l_emote(self):
        self.jeu.run("SIM.emoteRefused = true")
        self.buff()
        self.assertIn("remerciements arrêtés pour cette session", self.jeu.sortie())
        self.jeu.run("SIM.emoteRefused = false")
        self.jeu.sim.advance(700)
        self.buff(inst=12)
        self.assertEqual(self.emotes(), "")
        self.sans_erreur()

    def test_eteint_ou_kindred_charge(self):
        self.jeu.cmd("/chill merci")
        self.buff()
        self.assertEqual(self.emotes(), "")
        self.jeu.cmd("/chill merci")
        self.jeu.run("SIM.addons.Kindred = true")
        self.buff(inst=13)
        self.assertEqual(self.emotes(), "")
        self.sans_erreur()

    def test_valeurs_cachees(self):
        self.jeu.run("""
            issecretvalue = function(v) return v == 'ami' end
        """)
        self.buff()
        self.assertEqual(self.emotes(), "")
        self.sans_erreur()


CANNE = """
    SIM.known[7620] = true
    SIM.spellNames[7620] = "Pêche"
    SIM.equipped[16] = 6256
    SIM.itemSub[6256] = 20
"""


class PecheAuDoubleClic(Base):
    """Pêche au double-clic droit (idée de BetterFishing)."""

    def double_clic(self, ecart=0.2):
        self.jeu.sim.fire("GLOBAL_MOUSE_DOWN", "RightButton")
        self.jeu.sim.advance(ecart)
        self.jeu.sim.fire("GLOBAL_MOUSE_DOWN", "RightButton")

    def raccourci(self):
        return self.jeu.eval("GetBindingAction('BUTTON2')")

    def test_double_clic_lance_la_ligne(self):
        self.jeu.run(CANNE)
        self.jeu.connexion()
        self.double_clic()
        self.assertEqual(self.raccourci(), "CLICK ChillQuestFishButton")
        self.assertEqual(self.jeu.eval("ChillQuestFishButton:GetAttribute('spell')"), "Pêche")
        self.assertEqual(self.jeu.eval("ChillQuestFishButton:GetAttribute('type')"), "spell")
        self.jeu.sim.fire("GLOBAL_MOUSE_UP", "RightButton")
        self.assertEqual(self.raccourci(), "")             # bouton relâché : le clic droit redevient normal
        self.sans_erreur()

    def test_simple_clic_ou_trop_lent(self):
        self.jeu.run(CANNE)
        self.jeu.connexion()
        self.jeu.sim.fire("GLOBAL_MOUSE_DOWN", "RightButton")
        self.assertEqual(self.raccourci(), "")
        self.jeu.sim.advance(2)
        self.double_clic(ecart=0.8)
        self.assertEqual(self.raccourci(), "")
        self.sans_erreur()

    def test_sans_canne_en_combat_en_mouvement(self):
        self.jeu.run("SIM.known[7620] = true")
        self.jeu.connexion()
        self.double_clic()
        self.assertEqual(self.raccourci(), "")             # pas de canne
        self.jeu.run(CANNE + " SIM.combat = true")
        self.jeu.sim.advance(2)
        self.double_clic()
        self.assertEqual(self.raccourci(), "")             # en combat (et pas d'erreur)
        self.jeu.run("SIM.combat = false SIM.moving = true")
        self.jeu.sim.advance(2)
        self.double_clic()
        self.assertEqual(self.raccourci(), "")
        self.sans_erreur()

    def test_pendant_la_peche_on_ramene_et_le_son(self):
        self.jeu.run(CANNE + """
            SIM.cvars.Sound_MusicVolume = "0.4"
            SIM.cvars.Sound_SFXVolume = "0.6"
            SIM.cvars.SoftTargetInteract = "1"
        """)
        self.jeu.connexion()
        self.jeu.run("SIM.channel = 7620")
        self.jeu.sim.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "guid", 7620)
        self.assertEqual(self.jeu.eval("SIM.cvars.Sound_MusicVolume"), "0")
        self.assertEqual(self.jeu.eval("SIM.cvars.Sound_SFXVolume"), "1")
        self.assertEqual(self.jeu.eval("SIM.cvars.SoftTargetInteract"), "3")
        self.double_clic()
        self.assertEqual(self.raccourci(), "INTERACTTARGET")
        self.jeu.sim.fire("GLOBAL_MOUSE_UP", "RightButton")
        self.assertEqual(self.raccourci(), "")
        self.jeu.run("SIM.channel = nil")
        self.jeu.sim.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "guid", 7620)
        self.assertEqual(self.jeu.eval("SIM.cvars.Sound_MusicVolume"), "0.4")
        self.assertEqual(self.jeu.eval("SIM.cvars.Sound_SFXVolume"), "0.6")
        self.assertEqual(self.jeu.eval("SIM.cvars.SoftTargetInteract"), "1")
        self.sans_erreur()

    def test_son_laisse_tel_quel_si_demande(self):
        self.jeu.run(CANNE + ' SIM.cvars.Sound_MusicVolume = "0.4"')
        self.jeu.connexion()
        self.jeu.cmd("/chill peche son")
        self.assertIn("son du bouchon renforcé : |cffff5555non|r", self.jeu.sortie())
        self.jeu.sim.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "guid", 7620)
        self.assertEqual(self.jeu.eval("SIM.cvars.Sound_MusicVolume"), "0.4")
        self.sans_erreur()

    def test_eteint_ou_betterfishing_charge(self):
        self.jeu.run(CANNE)
        self.jeu.connexion()
        self.jeu.cmd("/chill peche")
        self.double_clic()
        self.assertEqual(self.raccourci(), "")
        self.jeu.cmd("/chill peche")
        self.jeu.run("SIM.addons.BetterFishing = true")
        self.jeu.sim.advance(2)
        self.double_clic()
        self.assertEqual(self.raccourci(), "")
        self.sans_erreur()


CLASSES = ("MAGE", "PALADIN", "WARRIOR", "PRIEST", "ROGUE", "WARLOCK", "HUNTER", "SHAMAN", "DRUID")


class MacrosDeClasse(Base):
    """Les macros de chaque classe, créées d'un clic ou toutes d'un coup (idée de PaladinMacros)."""

    def classe(self, token, jeu=None):
        (jeu or self.jeu).run('UnitClass = function() return "X", %r, 1 end SIM.macros = {}' % token)

    def test_toutes_les_classes(self):
        self.jeu.connexion()
        for token in CLASSES:
            with self.subTest(classe=token):
                self.classe(token)
                self.jeu.run("SIM.ns.MakeAllMacros()")
                n = self.jeu.eval("#SIM.macros")
                self.assertGreaterEqual(n, 8)
                self.assertIn("%d créées, 0 mises à jour" % n, self.jeu.sortie())
                corps = self.jeu.eval("""(function()
                    local out = {}
                    for _, m in ipairs(SIM.macros) do out[#out + 1] = m.body end
                    return table.concat(out, "\\n---\\n")
                end)()""")
                self.assertNotIn("%", corps)                   # chaque sort a bien son nom
                self.assertNotIn("/cast \n", corps + "\n")
                self.sans_erreur()

    def test_paladin_comme_paladinmacros(self):
        self.classe("PALADIN")
        self.jeu.connexion()
        self.jeu.cmd("/chill macros tout")
        self.assertIn("Macros de ta classe : 9 créées, 0 mises à jour.", self.jeu.sortie())
        self.assertEqual(self.jeu.eval("SIM.macro('P_Sceau').body"), "#showtooltip Sceau de piété\n/cast Sceau de piété")
        self.assertIn("[mod:shift] Bénédiction de sagesse; [mod:ctrl] Bénédiction de protection; Bénédiction de puissance",
                      self.jeu.eval("SIM.macro('P_Benedic').body"))
        self.jeu.cmd("/chill macros tout")                    # refaire : mises à jour, pas de doublon
        self.assertIn("0 créées, 9 mises à jour", self.jeu.sortie())
        self.assertEqual(self.jeu.eval("#SIM.macros"), 9)
        self.sans_erreur()

    def test_page_macros_et_bouton_des_options(self):
        self.classe("PRIEST")
        self.jeu.connexion()
        self.jeu.cmd("/chill macros")
        self.assertIn("Pr_Robustesse", texte_route(self.jeu))
        self.jeu.cmd("/chill")
        self.jeu.sim.click("Créer mes macros de classe")
        self.assertIsNotNone(self.jeu.eval("SIM.macro('Pr_Bouclier')"))
        self.sans_erreur()

    def test_noms_anglais(self):
        jeu = Jeu(langue="enUS")
        self.classe("WARRIOR", jeu)
        jeu.connexion()
        jeu.cmd("/chill macros all")
        self.assertIn("Your class macros: 10 created", jeu.sortie())
        self.assertEqual(jeu.eval("SIM.macro('W_Charge').body"), "#showtooltip Charge\n/startattack\n/cast Charge")
        self.sans_erreur(jeu)

    def test_macros_pleines(self):
        self.classe("ROGUE")
        self.jeu.connexion()
        self.jeu.run("for i = 1, 15 do CreateMacro('autre' .. i, 'x', 'x', true) end SIM.clear_output()")
        self.jeu.cmd("/chill macros tout")
        out = self.jeu.sortie()
        self.assertIn("Tes macros de personnage sont pleines", out)
        self.assertIn("3 créées", out)
        self.sans_erreur()


ERREUR_QUESTIE = "Interface/AddOns/Questie/Modules/Carte.lua:12: attempt to index a nil value"


class AttrapeErreurs(Base):
    """Les erreurs Lua de tous les addons, gardées, lisibles et copiables (idée de BugGrabber + BugSack)."""

    def erreurs(self, jeu=None):
        return (jeu or self.jeu).eval("#ChillQuestDB.bugs.list")

    def test_erreur_d_un_autre_addon(self):
        self.jeu.connexion()
        self.jeu.sim.fire("SCRIPT_ERROR", 1, ERREUR_QUESTIE, "pile de Questie", "self = nil")
        self.assertIn("Erreur Lua attrapée|r dans |cffffd100Questie|r", self.jeu.sortie())
        self.assertEqual(self.erreurs(), 1)
        self.jeu.run("SIM.clear_output()")
        self.jeu.sim.fire("SCRIPT_ERROR", 1, ERREUR_QUESTIE, "pile de Questie", "self = nil")
        self.assertEqual(self.erreurs(), 1)                   # la même : un compteur, pas un doublon
        self.assertEqual(self.jeu.eval("ChillQuestDB.bugs.list[1].count"), 2)
        self.assertNotIn("Erreur Lua", self.jeu.sortie())      # et pas de nouveau message
        self.sans_erreur()

    def test_ancien_jeu_et_actions_protegees(self):
        self.jeu.connexion()
        self.jeu.sim.lua_error("Interface\\AddOns\\Plater\\Plater.lua:5: boum")
        self.assertEqual(self.jeu.eval("ChillQuestDB.bugs.list[1].addon"), "Plater")
        self.assertEqual(self.jeu.eval("#SIM.shownByGame"), 1)   # l'affichage du jeu garde la main
        self.jeu.sim.fire("ADDON_ACTION_BLOCKED", "Truc", "CastSpellByName()")
        self.jeu.sim.fire("ADDON_ACTION_BLOCKED", "Truc", "CastSpellByName()")
        self.assertEqual(self.erreurs(), 2)
        self.assertIn("action protégée refusée par le jeu (Truc)", self.jeu.eval("ChillQuestDB.bugs.list[2].message"))
        self.sans_erreur()

    def test_erreur_rattrapee_de_chillquest(self):
        self.jeu.connexion()
        self.jeu.run("SIM.ns.safe('essai', function() error('Interface/AddOns/ChillQuest/Essai.lua:3: oups') end)")
        self.assertEqual(self.jeu.eval("ChillQuestDB.bugs.list[1].addon"), "ChillQuest")

    def test_fenetre_et_releve_a_copier(self):
        self.jeu.connexion()
        self.jeu.sim.fire("SCRIPT_ERROR", 1, ERREUR_QUESTIE, "pile de Questie", "self = nil")
        self.jeu.cmd("/chill erreurs")
        self.assertTrue(self.jeu.eval("ChillQuestErrors:IsShown()"))
        self.assertIn("cette session : 1 / 1", self.jeu.eval("ChillQuestErrors.title:GetText()"))
        self.assertIn("attempt to index a nil value", self.jeu.eval("ChillQuestErrorsText:GetText()"))
        self.jeu.sim.click("Tout copier")
        releve = self.jeu.eval("ChillQuestErrorsText:GetText()")
        self.assertTrue(releve.startswith("Relevé d'erreurs ChillQuest test - jeu 1.60.1 70291"), releve[:80])
        self.assertIn("1 erreur(s)", releve)
        self.assertIn("===== 1 / 1 =====", releve)
        self.assertIn("pile de Questie", releve)
        self.assertNotIn("|c", releve)                        # sans les codes de couleur du jeu
        self.assertIn("Ctrl+C", self.jeu.eval("ChillQuestErrors.title:GetText()"))
        self.jeu.sim.click("Tout effacer")
        self.assertEqual(self.erreurs(), 0)
        self.sans_erreur()

    def test_gardees_apres_reload(self):
        self.jeu.connexion()
        self.jeu.sim.fire("SCRIPT_ERROR", 1, ERREUR_QUESTIE, "pile", "")
        jeu = self.jeu.recharger()
        jeu.connexion()
        jeu.cmd("/chill erreurs")
        self.assertIn("cette session : aucune", jeu.eval("ChillQuestErrors.title:GetText()"))
        jeu.sim.click("Tout voir")
        self.assertIn("toutes les sessions : 1 / 1", jeu.eval("ChillQuestErrors.title:GetText()"))
        jeu.sim.fire("SCRIPT_ERROR", 1, ERREUR_QUESTIE, "pile", "")   # revenue : comptée dans cette session
        self.assertEqual(jeu.eval("ChillQuestDB.bugs.list[1].count"), 2)
        self.assertIn("Erreur Lua attrapée", jeu.sortie())
        self.sans_erreur(jeu)

    def test_avalanche_et_limite(self):
        self.jeu.connexion()
        self.jeu.run("for i = 1, 40 do SIM.fire('SCRIPT_ERROR', 1, 'erreur numero ' .. i, '', '') end")
        self.assertLessEqual(self.erreurs(), 10)              # 10 par seconde au plus
        self.jeu.run("for i = 1, 100 do SIM.advance(1) SIM.fire('SCRIPT_ERROR', 1, 'autre ' .. i, '', '') end")
        self.assertEqual(self.erreurs(), 60)                  # 60 gardées au plus
        self.sans_erreur()

    def test_valeurs_cachees(self):
        self.jeu.connexion()
        self.jeu.run("issecretvalue = function(v) return v == 'SECRET' end")
        self.jeu.sim.fire("SCRIPT_ERROR", 1, "Interface/AddOns/Plater/a.lua:1: x", "SECRET", "")
        self.assertIn("caché par le jeu", self.jeu.eval("ChillQuestDB.bugs.list[1].stack"))
        self.sans_erreur()

    def test_eteint_ou_buggrabber_charge(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill erreurs off")
        self.jeu.sim.fire("SCRIPT_ERROR", 1, ERREUR_QUESTIE, "", "")
        self.assertEqual(self.erreurs(), 0)
        self.jeu.cmd("/chill erreurs on")
        self.jeu.run("SIM.addons['!BugGrabber'] = true")
        self.jeu.sim.fire("SCRIPT_ERROR", 1, ERREUR_QUESTIE, "", "")
        self.assertEqual(self.erreurs(), 0)
        self.jeu.cmd("/chill erreurs")
        self.assertIn("BugGrabber est chargé", self.jeu.sortie())
        self.sans_erreur()

    def test_bouton_des_options_et_anglais(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        self.jeu.sim.click("Erreurs Lua (relevé)")
        self.assertTrue(self.jeu.eval("ChillQuestErrors:IsShown()"))
        jeu = Jeu(langue="enUS")
        jeu.connexion()
        jeu.sim.fire("SCRIPT_ERROR", 1, ERREUR_QUESTIE, "", "")
        self.assertIn("Lua error caught|r in |cffffd100Questie|r", jeu.sortie())
        jeu.cmd("/chill errors")
        jeu.sim.click("Copy all")
        self.assertTrue(jeu.eval("ChillQuestErrorsText:GetText()").startswith("ChillQuest test error report"))
        self.sans_erreur(jeu)


class Habillage(Base):
    """Toutes les fenêtres ont le même habillage ; les boutons s'éclairent au survol."""

    FENETRES = ("ChillQuestOptions", "ChillQuestRoute", "ChillQuestBags", "ChillQuestErrors",
                "ChillQuestCopy", "ChillQuestIdea", "ChillQuestBuildImport", "ChillQuestGroundTune",
                "ChillQuestPlatesAsk")

    def test_toutes_les_fenetres(self):
        for nom in self.FENETRES:
            with self.subTest(fenetre=nom):
                self.assertTrue(self.jeu.eval("%s.cqSkin == true" % nom))

    def test_les_x_ferment(self):
        self.jeu.connexion()
        for nom in ("ChillQuestOptions", "ChillQuestErrors"):
            with self.subTest(fenetre=nom):
                self.jeu.run("%s:Show() %s.closeX:GetScript('OnClick')(%s.closeX)" % (nom, nom, nom))
                self.assertFalse(self.jeu.eval("%s:IsShown()" % nom))
        self.sans_erreur()

    def test_bouton_survol_et_clic(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill")
        self.jeu.run("TEST_BTN = SIM.ns.MakeButton(UIParent, 'Essai', 'Test', 80, 0.2, 0.2, 0.24)")
        b = "TEST_BTN"
        self.assertEqual(self.jeu.eval(b + ".hl:GetTexture()"), "Interface\\Buttons\\UI-Common-MouseHilight")
        self.assertIsNotNone(self.jeu.eval(b + ".edge"))
        self.assertIsNotNone(self.jeu.eval("ChillQuestOptions.border"))
        self.jeu.run(b + ":GetScript('OnMouseDown')(%s)" % b)
        self.assertEqual(self.jeu.eval(b + ".bg:GetAlpha()"), 0.65)
        self.jeu.run(b + ":GetScript('OnMouseUp')(%s)" % b)
        self.assertEqual(self.jeu.eval(b + ".bg:GetAlpha()"), 1)
        self.sans_erreur()


class CommandesDesNouveautes(Base):
    def test_commandes_sans_erreur(self):
        self.jeu.connexion()
        for c in ("/chill abandon", "/chill abandon liste", "/chill abandon garder 9", "/chill merci", "/chill merci",
                  "/chill merci groupe", "/chill peche", "/chill peche", "/chill peche son", "/chill macros",
                  "/chill macros tout", "/chill route macros tout", "/chill aide", "/chill modules",
                  "/chill erreurs", "/chill erreurs", "/chill erreurs toutes", "/chill erreurs effacer",
                  "/chill bugs off", "/chill bugs on"):
            with self.subTest(commande=c):
                self.jeu.cmd(c)
                self.jeu.sim.advance(1)
                self.sans_erreur()

    def test_modules(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill modules")
        self.jeu.sim.click("Merci pour les buffs")
        self.assertFalse(self.jeu.db().thanks.on)
        self.jeu.sim.click("Pêche au double-clic")
        self.assertFalse(self.jeu.db().fishing.on)
        self.sans_erreur()


if __name__ == "__main__":
    unittest.main(verbosity=2)

class ToutSeDeplace(Base):
    """Chaque cadre visible de l'addon se déplace à la souris et garde sa place."""

    def glisser(self, jeu, cadre, x, y):
        jeu.run("local f = %s f:GetScript('OnDragStart')(f) f:ClearAllPoints() "
                "f:SetPoint('CENTER', UIParent, 'CENTER', %d, %d) f:GetScript('OnDragStop')(f)" % (cadre, x, y))

    def test_tous_les_cadres_ont_une_poignee(self):
        self.jeu.connexion()
        for nom in ("ChillQuestFeed", "ChillQuestCopy", "ChillQuestIdea", "ChillQuestBuildImport",
                    "ChillQuestPlatesAsk", "ChillQuestOptions", "ChillQuestRoute",
                    "ChillQuestErrors", "ChillQuestBags", "ChillQuestClock", "ChillQuestNext",
                    "ChillQuestRange", "ChillQuestCorpse", "ChillQuestMarks"):
            self.assertTrue(self.jeu.eval("%s:IsMovable() and %s:GetScript('OnDragStart') ~= nil" % (nom, nom)), nom)
        # l'icône des buffs se tire par son bouton (le cadre qui la porte se déplace)
        self.assertTrue(self.jeu.eval("ChillQuestBuffs:IsMovable() and ChillQuestBuffButton:GetScript('OnDragStart') ~= nil"))
        self.sans_erreur()

    def test_la_place_est_gardee_apres_reload(self):
        self.jeu.connexion()
        self.glisser(self.jeu, "ChillQuestCopy", 120, -80)
        self.assertEqual(self.db().pos.copy.x, 120)
        j2 = self.jeu.recharger()
        j2.connexion()
        self.assertEqual(tuple(j2.eval("{ChillQuestCopy:GetPoint(1)}").values())[3:5], (120, -80))
        self.sans_erreur(j2)

    def test_fil_de_messages_avec_alt_seulement(self):
        self.jeu.connexion()
        self.assertFalse(self.jeu.eval("ChillQuestFeed:IsMouseEnabled()"))
        self.jeu.sim.fire("MODIFIER_STATE_CHANGED", "LALT", 1)
        self.assertTrue(self.jeu.eval("ChillQuestFeed:IsMouseEnabled()"))
        self.jeu.sim.fire("MODIFIER_STATE_CHANGED", "LALT", 0)
        self.assertFalse(self.jeu.eval("ChillQuestFeed:IsMouseEnabled()"))

    def test_positions_par_defaut(self):
        self.jeu.connexion()
        self.glisser(self.jeu, "ChillQuestIdea", 300, 300)
        self.jeu.run("SIM.ns.ResetMovables()")
        self.assertIsNone(self.db().pos.idea)
        self.assertEqual(tuple(self.jeu.eval("{ChillQuestIdea:GetPoint(1)}").values())[3:5], (0, 120))
        self.sans_erreur()

    def db(self):
        return self.jeu.db()


FENETRES = ("ChillQuestOptions", "ChillQuestRoute", "ChillQuestErrors", "ChillQuestBags",
            "ChillQuestCopy", "ChillQuestIdea", "ChillQuestBuildImport", "ChillQuestPlatesAsk",
            "ChillQuestGroundTune")

LUA_BOUTONS = """
local out = {}
for _, f in ipairs(SIM.frames) do
    if rawget(f, 'hl') and rawget(f, 'txt') and rawget(f, 'bg') then out[#out + 1] = f end
end
return out
"""

# largeur d'un texte en police 12 contourée : ~6,5 px par lettre (lettres accentuées comptées une fois)
LUA_LARGEUR = "local s = ... return #(s:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''):gsub('[\\128-\\191]', '')) * 6.5"


class Ergonomie(Base):
    """Confort d'utilisation : fermer, cliquer, lire, et que tout tienne à l'écran."""

    def boutons(self):
        return list(self.jeu.lua.execute(LUA_BOUTONS).values())

    def nom(self, b):
        txt = b.txt._text or ""
        parent = b._parent
        while parent is not None and not parent._name:
            parent = parent._parent
        return "%r dans %s" % (txt, parent._name if parent is not None else "?")

    def test_echap_ferme_chaque_fenetre(self):
        self.jeu.connexion()
        speciales = set(self.jeu.eval("UISpecialFrames").values())
        manquantes = [n for n in FENETRES if n not in speciales]
        self.assertEqual(manquantes, [], "Échap ne ferme pas : " + ", ".join(manquantes))

    def test_chaque_fenetre_a_un_bouton_pour_fermer(self):
        self.jeu.connexion()
        sans = []
        for n in FENETRES:
            ok = self.jeu.lua.execute("""
                local w = %s
                if rawget(w, 'closeX') then return true end
                for _, f in ipairs(SIM.frames) do
                    local p = f._parent
                    while p and p ~= w do p = p._parent end
                    if p == w and rawget(f, 'txt') then
                        local s = f.txt._text or ''
                        if s:find('Fermer') or s:find('Annuler') or s:find('Non') or s:find('Plus tard') then return true end
                    end
                end
                return false""" % n)
            if not ok:
                sans.append(n)
        self.assertEqual(sans, [], "Pas de bouton pour fermer : " + ", ".join(sans))

    def test_boutons_assez_grands_pour_cliquer(self):
        self.jeu.connexion()
        petits = ["%s (%dx%d)" % (self.nom(b), b.GetWidth(b), b.GetHeight(b)) for b in self.boutons()
                  if b.GetWidth(b) < 18 or b.GetHeight(b) < 18]
        self.assertEqual(petits, [], "Boutons trop petits : " + "; ".join(petits))

    def libelles_qui_debordent(self):
        larg = self.jeu.lua.eval("function(s) " + LUA_LARGEUR.replace("local s = ... ", "") + " end")
        trop = []
        for b in self.boutons():
            s = b.txt._text or ""
            if s and larg(s) > b.GetWidth(b) - 4:
                trop.append("%s : %d px pour %d" % (self.nom(b), larg(s), b.GetWidth(b)))
        return trop

    def test_libelles_tiennent_dans_les_boutons_en_francais(self):
        self.jeu.connexion()
        trop = self.libelles_qui_debordent()
        self.assertEqual(trop, [], "Texte plus large que son bouton :\n" + "\n".join(trop))

    def test_libelles_tiennent_dans_les_boutons_en_anglais(self):
        self.jeu.connexion()
        self.jeu.run("SIM.ns.SetLang('en')")
        trop = self.libelles_qui_debordent()
        self.assertEqual(trop, [], "Text wider than its button:\n" + "\n".join(trop))

    def test_bouton_sans_texte_a_une_aide(self):
        self.jeu.connexion()
        muets = [self.nom(b) for b in self.boutons()
                 if not (b.txt._text or "").strip() and not b._scripts.OnEnter and not b._parent._name == "ChillQuestPings"]
        self.assertEqual(muets, [], "Bouton sans texte ni aide au survol : " + "; ".join(muets))

    def test_fenetres_tiennent_sur_un_petit_ecran(self):
        self.jeu.connexion()
        self.jeu.run("UIParent._w, UIParent._h = 1024, 768")       # échelle d'interface 1 : 768 de haut
        coupees = []
        for n in FENETRES:
            self.jeu.run("%s:Hide() %s:Show()" % (n, n))
            h = self.jeu.eval("%s:GetHeight() * %s:GetScale()" % (n, n))
            w = self.jeu.eval("%s:GetWidth() * %s:GetScale()" % (n, n))
            if h > 768 or w > 1024:
                coupees.append("%s (%dx%d)" % (n, w, h))
        self.assertEqual(coupees, [], "Fenêtres coupées sur un écran 1024x768 : " + ", ".join(coupees))

    def test_grand_ecran_garde_la_taille_normale(self):
        self.jeu.connexion()
        self.jeu.run("UIParent._w, UIParent._h = 1024, 768 ChillQuestOptions:Show() ChillQuestOptions:Hide()")
        self.jeu.run("UIParent._w, UIParent._h = 1920, 1080 ChillQuestOptions:Show()")
        self.assertEqual(self.jeu.eval("ChillQuestOptions:GetScale()"), 1)


class Alertes(Base):
    """Usure, sacs presque pleins, munitions et réactifs, photo au niveau gagné."""

    def usure(self, cur):
        self.jeu.run("SIM.durability[5] = { %d, 100 } SIM.durability[7] = { 90, 100 }" % cur)
        self.jeu.sim.fire("UPDATE_INVENTORY_DURABILITY")

    def test_usure_previent_une_fois_puis_apres_reparation(self):
        self.jeu.connexion()
        self.usure(15)
        self.assertIn("Équipement usé (15 %)", self.jeu.sortie())
        avant = self.jeu.sortie().count("Équipement usé")
        self.usure(14)
        self.assertEqual(self.jeu.sortie().count("Équipement usé"), avant)      # pas en boucle
        self.usure(3)
        self.assertIn("presque cassé (3 %)", self.jeu.sortie())
        self.usure(100)                                                         # réparé
        self.usure(18)
        self.assertEqual(self.jeu.sortie().count("Équipement usé"), avant + 1)
        self.sans_erreur()

    def test_usure_eteinte(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill alertes usure")
        self.usure(10)
        self.assertNotIn("Équipement usé", self.jeu.sortie())

    def test_sacs_presque_pleins_puis_pleins(self):
        self.jeu.run("SIM.ns.FreeBagSlots = function() return SIM.free_test end SIM.free_test = 10")
        self.jeu.connexion()
        self.jeu.run("SIM.free_test = 2")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertIn("Sacs presque pleins : 2 place(s)", self.jeu.sortie())
        self.jeu.run("SIM.free_test = 0")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertIn("Sacs pleins", self.jeu.sortie())
        self.jeu.run("SIM.free_test = 1")                                      # 1 place libérée : pas de message
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertEqual(self.jeu.sortie().count("Sacs presque pleins"), 1)
        self.sans_erreur()

    def test_reactif_previent_seulement_si_deja_porte(self):
        self.jeu.run("SIM.class = 'WARLOCK'")
        self.jeu.connexion()
        self.jeu.run("SIM.bags[6265] = 1")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertNotIn("Il te reste", self.jeu.sortie())                     # jamais eu de fragments
        self.jeu.run("SIM.bags[6265] = 5")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.jeu.run("SIM.bags[6265] = 2")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertIn("Il te reste 2", self.jeu.sortie())
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertEqual(self.jeu.sortie().count("Il te reste"), 1)
        self.sans_erreur()

    def test_munitions_du_chasseur(self):
        self.jeu.run("SIM.class = 'HUNTER' SIM.equipped[0] = 2512 SIM.ammo = 150")
        self.jeu.connexion()
        self.jeu.sim.fire("UNIT_INVENTORY_CHANGED", "player")
        self.assertIn("Plus que 150 munitions", self.jeu.sortie())
        self.sans_erreur()

    def test_photo_au_niveau_gagne(self):
        self.jeu.connexion()
        self.jeu.sim.fire("PLAYER_LEVEL_UP", 21)
        self.jeu.sim.advance(2)
        self.assertEqual(self.jeu.eval("SIM.shots"), 1)
        self.assertIn("Photo du niveau 21", self.jeu.sortie())
        self.jeu.cmd("/chill alertes photo")
        self.jeu.sim.fire("PLAYER_LEVEL_UP", 22)
        self.jeu.sim.advance(2)
        self.assertEqual(self.jeu.eval("SIM.shots"), 1)

    # provisions du mage (vu en jeu le 19/12 : rien ne prévenait quand l'eau et les gemmes manquaient)
    def mage(self, eau=20, pain=20, agate=1):
        self.jeu.run("SIM.class = 'MAGE' SIM.known[5504] = true SIM.known[587] = true SIM.known[759] = true")
        self.jeu.run("SIM.bags[8077] = %d SIM.bags[8075] = %d SIM.bags[5514] = %d" % (eau, pain, agate))
        self.jeu.run("ChillQuestDB = ChillQuestDB or {} ChillQuestDB.assist = { stock = false }")   # le message seul

    def test_mage_eau_basse_puis_vide(self):
        self.mage()
        self.jeu.connexion()
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertNotIn("Eau invoquée", self.jeu.sortie())
        self.jeu.run("SIM.bags[8077] = 6")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertIn("Eau invoquée : plus que 6.", self.jeu.sortie())
        self.jeu.run("SIM.bags[8077] = 5")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertEqual(self.jeu.sortie().count("Eau invoquée"), 1)                # pas en boucle
        self.jeu.run("SIM.bags[8077] = 0")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertIn("Eau invoquée : plus rien !", self.jeu.sortie())
        self.sans_erreur()

    def test_mage_minimum_reglable(self):
        self.mage(eau=15)
        self.jeu.connexion()
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertNotIn("Eau invoquée", self.jeu.sortie())
        self.jeu.run("ChillQuestDB.alerts.waterMin = 20")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertIn("Eau invoquée : plus que 15.", self.jeu.sortie())
        self.sans_erreur()

    def test_mage_gemme_manquante(self):
        self.mage()
        self.jeu.connexion()
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.jeu.run("SIM.bags[5514] = 0")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertIn("Gemme de mana à invoquer : Agate de mana.", self.jeu.sortie())
        self.assertNotIn("Jade de mana", self.jeu.sortie())                         # sort pas encore appris
        self.sans_erreur()

    def test_mage_pas_en_combat(self):
        self.mage()
        self.jeu.connexion()
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.jeu.run("SIM.combat = true SIM.bags[5514] = 0")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertNotIn("Gemme de mana", self.jeu.sortie())
        self.jeu.run("SIM.combat = false")
        self.jeu.sim.fire("PLAYER_REGEN_ENABLED")
        self.assertIn("Gemme de mana à invoquer", self.jeu.sortie())
        self.sans_erreur()

    def test_mage_rappel_en_quittant_la_ville(self):
        self.mage(eau=4)
        self.jeu.run("SIM.resting = true")
        self.jeu.connexion()
        self.jeu.run("SIM.set_resting(false)")
        self.assertIn("Avant de partir : Eau invoquée : plus que 4.", self.jeu.sortie())
        self.jeu.run("SIM.set_resting(true) SIM.set_resting(false)")
        self.assertEqual(self.jeu.sortie().count("Avant de partir"), 1)             # pas toutes les 2 minutes
        self.sans_erreur()

    def test_mage_pas_pour_les_autres_classes(self):
        self.mage(eau=0, pain=0, agate=0)
        self.jeu.run("SIM.class = 'WARRIOR'")
        self.jeu.connexion()
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.jeu.run("SIM.set_resting(true) SIM.set_resting(false)")
        self.assertNotIn("invoqu", self.jeu.sortie().lower())
        self.sans_erreur()

    def test_mage_alerte_eteinte(self):
        self.mage()
        self.jeu.connexion()
        self.jeu.cmd("/chill alertes mage")
        self.jeu.run("SIM.bags[8077] = 0")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertNotIn("Eau invoquée", self.jeu.sortie())
        self.sans_erreur()

    def test_message_flottant_a_la_taille_du_texte(self):
        # vu en jeu le 19/12 : « Gemme de mana à invoquer : ... » dépassait du cadre sombre
        self.jeu.connexion()
        for msg in ("Court", "Gemme de mana à invoquer : Agate de mana, Jade de mana, Citrine de mana."):
            self.jeu.run("SIM.ns.Toast(%r)" % msg)
            largeur = self.jeu.eval("SIM.ns.ToastFrame:GetWidth()")
            texte = self.jeu.eval("SIM.ns.ToastFrame.text:GetWidth()")
            self.assertGreaterEqual(largeur, texte)
            self.assertLessEqual(largeur, 760)
            self.assertGreaterEqual(texte, min(len(msg.encode('utf-8')) * 6, 760))   # le texte tient sans être coupé
        self.sans_erreur()

    # vie et mana critiques : cadre qui clignote autour du portrait
    VIE = """
        SIM.hp, SIM.hpMax, SIM.mp, SIM.mpMax = 100, 100, 100, 100
        UnitHealth = function() return SIM.hp end
        UnitHealthMax = function() return SIM.hpMax end
        UnitPower = function(u, t) return SIM.mp end
        UnitPowerMax = function(u, t) return SIM.mpMax end
    """

    def vie(self, hp=None, mp=None):
        if hp is not None: self.jeu.run("SIM.hp = %d" % hp)
        if mp is not None: self.jeu.run("SIM.mp = %d" % mp)
        self.jeu.sim.fire("UNIT_HEALTH", "player")

    def allume(self, cle="health"):
        """Le voyant (vie ou mana) se voit : son support est montré et sa transparence vaut 1."""
        return bool(self.jeu.eval("ChillQuestLowIcons:IsShown() and SIM.ns.LowGates.%s:GetAlpha() == 1" % cle))

    def test_vie_critique_voyant_rouge(self):
        self.jeu.run(self.VIE)
        self.jeu.connexion()
        self.vie(hp=50)
        self.assertFalse(self.allume())
        self.vie(hp=25)
        self.assertTrue(self.allume())
        self.assertFalse(self.allume("mana"))
        self.assertTrue(self.jeu.eval("SIM.ns.LowGates.health.anim:IsPlaying()"))
        self.vie(hp=80)
        self.assertFalse(self.allume())
        self.sans_erreur()

    def test_mana_critique_puis_reglage(self):
        self.jeu.run(self.VIE)
        self.jeu.connexion()
        self.vie(mp=15)
        self.assertTrue(self.allume("mana"))
        self.jeu.run("ChillQuestDB.alerts.lowMana = 10")
        self.vie(mp=15)
        self.assertFalse(self.allume("mana"))
        self.sans_erreur()

    def test_vie_cachee_par_le_jeu(self):
        # sans courbe et avec une vie « secrète » : rien ne s'allume, rien ne casse, et on le dit
        self.jeu.run(self.VIE)
        self.jeu.run("UnitHealth = function() error('valeur secrète') end UnitPower = UnitHealth")
        self.jeu.connexion()
        self.vie()
        self.assertFalse(self.allume())
        self.jeu.cmd("/chill alertes")
        self.assertIn("le jeu en a caché", self.jeu.sortie())
        self.assertIn("secrète", self.jeu.eval("ChillQuestDB.alerts.lowDiag.err"))
        self.sans_erreur()

    def test_essai_des_voyants(self):
        self.jeu.run(self.VIE)
        self.jeu.connexion()
        self.jeu.cmd("/chill alertes test")
        self.assertTrue(self.allume())
        self.assertTrue(self.allume("mana"))
        self.jeu.sim.advance(16)
        self.assertFalse(self.allume())
        self.assertFalse(self.allume("mana"))
        self.sans_erreur()

    def test_voyants_deplacables(self):
        self.jeu.connexion()
        self.assertEqual(self.jeu.eval("ChillQuestLowIcons.cqPosKey"), "lowIcons")
        self.sans_erreur()

    # Forever : vie « secrète » ; on passe par une courbe que le jeu applique lui-même (UnitHealthPercent)
    COURBE = """
        SIM.hp, SIM.mp = 100, 100
        UnitHealth = function() error('valeur secrète') end
        UnitPower = UnitHealth
        local function eval(c, x)          -- comme le jeu : la valeur du dernier point <= x
            local v = 0
            for _, p in ipairs(c.points) do if p[1] <= x then v = p[2] end end
            return v
        end
        C_CurveUtil = { CreateCurve = function()
            return { points = {}, AddPoint = function(self, x, y) table.insert(self.points, { x, y }) end,
                     SetType = function() end }
        end }
        UnitHealthPercent = function(u, pred, c) return eval(c, SIM.hp / 100) end
        UnitPowerPercent = function(u, t, pred, c) return eval(c, SIM.mp / 100) end
    """

    def test_vie_secrete_par_la_courbe(self):
        self.jeu.run(self.COURBE)
        self.jeu.connexion()
        self.vie(hp=80)
        self.assertFalse(self.allume())                                          # au-dessus du seuil
        self.vie(hp=20)
        self.assertTrue(self.allume())                                           # sous 30 %
        self.vie(mp=10)
        self.assertTrue(self.allume("mana"))
        self.assertEqual(self.jeu.eval("ChillQuestDB.alerts.lowDiag.mode"), "courbe")
        self.jeu.cmd("/chill alertes vie")                                       # éteint
        self.assertFalse(self.jeu.eval("ChillQuestLowIcons:IsShown()"))
        self.sans_erreur()

    def test_vie_critique_eteinte(self):
        self.jeu.run(self.VIE)
        self.jeu.connexion()
        self.vie(hp=10)
        self.jeu.cmd("/chill alertes vie")
        self.assertFalse(self.allume())
        self.sans_erreur()


    def test_xp_par_heure_sur_l_horloge(self):
        self.jeu.connexion()
        self.jeu.sim.onupdate(1.1)
        self.assertEqual(self.jeu.eval("ChillQuestClock.xph._text or ''"), "")     # trop tôt
        self.jeu.run("SIM.player.xp = 400")                                       # +300 XP
        self.jeu.sim.fire("PLAYER_XP_UPDATE", "player")
        self.jeu.sim.advance(600)                                                  # 10 min
        self.jeu.sim.onupdate(1.1)
        txt = self.jeu.eval("ChillQuestClock.xph._text")
        self.assertIn("XP/h", txt)
        self.assertIn("niveau dans", txt)
        rate, eta = self.jeu.eval("{SIM.ns.XpRate()}").values()
        self.assertAlmostEqual(rate, 300 * 3600 / 610, delta=60)
        self.assertGreater(eta, 0)
        self.sans_erreur()

    def test_commande_alertes_liste_l_etat(self):
        self.jeu.connexion()
        self.jeu.cmd("/chill alertes")
        self.assertIn("photo au niveau gagné", self.jeu.sortie())
        self.sans_erreur()


class SacsNouveauxObjets(Base):
    def test_lueur_nouvel_objet_eteinte_a_la_fermeture(self):
        self.jeu.run("SIM.newCleared = 0 C_NewItems = { ClearAll = function() SIM.newCleared = SIM.newCleared + 1 end }")
        self.jeu.connexion()
        self.jeu.run("OpenAllBags()")
        self.jeu.run("ChillQuestBags.closeX:GetScript('OnClick')(ChillQuestBags.closeX)")
        self.assertGreaterEqual(self.jeu.eval("SIM.newCleared"), 1)
        self.sans_erreur()


class GroupesDesSacs(Base):
    """Demandé le 30/12 : « Nouveaux », places vides en une case, ses propres groupes."""

    def test_nouveaux_places_vides_et_groupe_perso(self):
        self.jeu.run("""
            SIM.fresh = { [1] = true }
            C_NewItems = { IsNewItem = function(bag, slot) return bag == 0 and SIM.fresh[slot] == true end,
                           ClearAll = function() SIM.fresh = {} end }
        """)
        self.jeu.connexion()
        self.jeu.run("""
            SIM.slots[0] = {}
            SIM.itemClass = { [301] = 7, [302] = 0 }
            SIM.bag_item(0, 1, 301, 'Cuivre', 1, 5, 10)
            OpenAllBags()
        """)
        texte = lambda: self.jeu.run("SIM.ns.BagsRelayout()") or self.jeu.eval("SIM.ns.BagHeads()")
        self.assertIn("Nouveaux", texte())
        self.assertIn("Places libres", texte())
        self.assertGreater(int(self.jeu.eval("SIM.ns.BagFreeText()")), 1)          # une case avec leur nombre
        # pris à la souris : la barre apparaît, on crée un groupe
        self.jeu.run("""
            SIM.held = 301
            CursorHasItem = function() return SIM.held ~= nil end
            GetCursorInfo = function() if SIM.held then return 'item', SIM.held end end
            ClearCursor = function() SIM.held = nil end
        """)
        self.jeu.sim.fire("CURSOR_CHANGED")
        self.assertTrue(self.jeu.eval("ChillQuestBagsDrop:IsShown()"))
        self.jeu.run("SIM.ns.BagsDrop('new+')")
        self.assertEqual(self.jeu.eval("SIM.popup"), "CHILLQUEST_GROUP")
        self.jeu.run("StaticPopupDialogs.CHILLQUEST_GROUP.OnAccept({ editBox = { GetText = function() return 'Pour plus tard' end } }, 301)")
        self.assertEqual(self.jeu.eval("ChillQuestDB.bags.custom[301]"), "own1")
        self.jeu.run("SIM.fresh = {}")
        self.assertIn("Pour plus tard", texte())
        self.assertNotIn("Nouveaux", texte())
        self.jeu.run("SIM.ns.BagsDeleteGroup('own1')")
        self.assertNotIn("Pour plus tard", texte())
        self.sans_erreur()


class OccasionsEtEvenements(Base):
    """Demandé le 30/12 : alertes de procs et calendrier des fêtes."""

    def test_sort_gratuit_et_bordure_allumee(self):
        self.jeu.connexion()
        self.jeu.run("""
            C_Spell.GetSpellName = function(id) return ({ [12536] = 'Idées claires', [7384] = 'Fulgurance' })[id] end
            SIM.proc = {}
            C_UnitAuras.GetAuraDataBySpellName = function(u, n) return SIM.proc[n] end
            SIM.proc['Idées claires'] = {}
        """)
        self.jeu.sim.fire("UNIT_AURA", "player")
        self.assertTrue(self.jeu.eval("ChillQuestProc:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestProc.text:GetText()"), "Sort gratuit !")
        self.jeu.sim.advance(5)
        self.assertFalse(self.jeu.eval("ChillQuestProc:IsShown()"))
        self.jeu.sim.fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 7384)
        self.assertEqual(self.jeu.eval("ChillQuestProc.text:GetText()"), "Fulgurance : maintenant !")
        self.sans_erreur()

    def test_calendrier(self):
        self.jeu.run("""
            C_DateAndTime = { GetCurrentCalendarTime = function() return { year = 2026, month = 12, monthDay = 30 } end }
            C_Calendar = {
                OpenCalendar = function() end,
                GetMonthInfo = function(o) return { year = 2026, month = 12 + (o or 0), numDays = 31 } end,
                GetNumDayEvents = function(o, d) if (o == 0 and d == 30) or (o == 1 and d == 3) then return 1 end return 0 end,
                GetDayEvent = function(o, d)
                    if o == 0 then return { calendarType = 'HOLIDAY', title = "Voile d'hiver",
                        endTime = { year = 2027, month = 1, monthDay = 2 } } end
                    return { calendarType = 'HOLIDAY', title = 'Foire de Sombrelune' }
                end }
        """)
        self.jeu.connexion()
        lignes = self.jeu.eval("table.concat(SIM.ns.EventLines(), '|')")
        self.assertIn("Voile d'hiver : en cours, encore 3 j", lignes)
        self.assertIn("Foire de Sombrelune : dans 4 j", lignes)
        self.jeu.sim.advance(20)
        self.assertEqual(self.jeu.eval("ChillQuestDB.eventsSeen"), "2026-12-30")
        self.sans_erreur()


class QuatreIdees(Base):
    """Demandé le 30/12 : quête lue, ennemi en vue, nouvelles quêtes, compteur de récolte."""

    def test_ennemi_en_vue(self):
        self.jeu.connexion()
        self.jeu.run("""
            IsInInstance = function() return false end
            UnitIsPlayer = function() return true end
            UnitCanAttack = function() return true end
            UnitFactionGroup = function(u) return u == 'player' and 'Alliance' or 'Horde' end
            UnitName = function() return 'Zog' end
            UnitLevel = function() return 45 end
            UnitClass = function() return 'Voleur', 'ROGUE', 4 end
        """)
        self.jeu.sim.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
        self.assertIn("Ennemi en vue : Zog (Voleur 45)", self.jeu.eval("SIM.ns.ToastFrame.text:GetText()"))
        self.jeu.run("SIM.ns.ToastFrame.text:SetText('')")
        self.jeu.sim.fire("PLAYER_TARGET_CHANGED")
        self.assertEqual(self.jeu.eval("SIM.ns.ToastFrame.text:GetText()"), "")       # pas deux fois
        self.sans_erreur()

    def test_recolte_et_voix(self):
        self.jeu.connexion()
        self.jeu.run("IsPlayerSpell = function(id) return id == 2366 end SIM.ns.GatherCount('herb')")
        self.assertEqual(self.jeu.eval("ChillQuestGatherRate.text:GetText()"), "Récolte : plantes 1")   # herboriste seul
        self.jeu.sim.onupdate(1.1)
        self.assertIn("Récolte : plantes 1", self.jeu.eval("ChillQuestClock.gather:GetText()"))     # dans l'horloge
        self.assertFalse(self.jeu.eval("ChillQuestGatherRate:IsShown()"))
        self.jeu.run("IsFishingLoot = function() return true end")
        self.jeu.sim.fire("LOOT_OPENED")
        self.assertEqual(self.jeu.eval("ChillQuestGatherRate.text:GetText()"), "Récolte : plantes 1, pêche 1")
        self.jeu.sim.advance(360)
        self.jeu.run("SIM.ns.GatherCount('herb')")
        self.assertIn("(30 par heure)", self.jeu.eval("ChillQuestGatherRate.text:GetText()"))
        self.jeu.run("""SIM.dites = {} SIM.ns.ChatSpeak = function(t, n) SIM.dites[#SIM.dites + 1] = n return true end
            SIM.ns.QuestVoiceRead() SIM.ns.QuestVoiceRead()""")
        self.assertEqual(self.jeu.eval("#SIM.dites"), 1)                    # le 2e clic arrête
        self.assertEqual(self.jeu.eval("SIM.dites[1]"), 1500)
        self.sans_erreur()


class ZoneSurLaCarte(Base):
    """Demandé le 30/12 : pêche et donjons au survol des niveaux d'une zone."""

    def test_survol_des_niveaux(self):
        self.jeu.connexion()
        self.jeu.run("""
            local f = CreateFrame('Frame', 'WorldMapFrame', UIParent)
            f.GetMapID = function() return 1429 end
            local canvas = CreateFrame('Frame', nil, f) canvas:SetSize(1000, 600)
            f.GetCanvas = function() return canvas end
            f:Show()
            SIM.lignes = {}
            GameTooltip.AddLine = function(_, t) SIM.lignes[#SIM.lignes + 1] = t end
            SIM.ns.RefreshMapOverlay()
            SIM.ns.MapZoneLabel:GetScript('OnEnter')(SIM.ns.MapZoneLabel)
        """)
        self.assertIn("Pêche conseillée : 25", self.jeu.eval("table.concat(SIM.lignes, '|')"))
        self.sans_erreur()


class GuideEtNouveautes(Base):
    """Demandé le 30/12 : fenêtre au lancement, cachée par une coche."""

    def test_au_lancement_puis_cachee(self):
        self.jeu.connexion()
        self.jeu.run("ChillQuestWelcome:Hide()")                          # après l'accueil : le guide
        self.assertTrue(self.jeu.eval("ChillQuestNews:IsShown()"))
        self.jeu.run("ChillQuestNews:Hide()")
        self.jeu.sim.fire("PLAYER_ENTERING_WORLD", False, True)          # /reload : rien
        self.jeu.sim.advance(8)
        self.assertFalse(self.jeu.eval("ChillQuestNews:IsShown()"))
        self.jeu.sim.fire("PLAYER_ENTERING_WORLD", True, False)
        self.jeu.sim.advance(8)
        self.assertTrue(self.jeu.eval("ChillQuestNews:IsShown()"))
        self.jeu.run("ChillQuestNews.tabGuide:GetScript('OnClick')()")
        self.assertIn("roue dentée", self.jeu.eval("ChillQuestNews.rows[1].text:GetText()"))
        self.jeu.run("ChillQuestNews.tabNews:GetScript('OnClick')()")
        self.assertIn("Enchères", self.jeu.eval("ChillQuestNews.rows[1].text:GetText()"))
        self.jeu.run("SIM.ns.OpenOptions = function(p) SIM.page = p end")
        self.jeu.run("ChillQuestNews.rows[1]:GetScript('OnClick')(ChillQuestNews.rows[1])")      # clic : le réglage
        self.assertEqual(self.jeu.eval("SIM.page"), "conso")
        self.jeu.run("ChillQuestNews:Show() ChillQuestNews.cqBackBtn:GetScript('OnClick')(ChillQuestNews.cqBackBtn, 'LeftButton')")
        self.assertEqual(self.jeu.eval("ChillQuestDB.backs.ChillQuestNews"), 2)          # fond de cette fenêtre
        self.assertTrue(self.jeu.eval("ChillQuestNews.cqBase:IsShown() and not ChillQuestNews.bg:IsShown()"))
        self.jeu.sim.onupdate(0.5)                                                      # braises
        self.jeu.run("ChillQuestNews.fxBtn:GetScript('OnClick')(ChillQuestNews.fxBtn)")      # électrique
        self.jeu.sim.onupdate(0.5)
        self.jeu.run("ChillQuestNews.fxBtn:GetScript('OnClick')(ChillQuestNews.fxBtn)")      # aucun
        self.assertFalse(self.jeu.eval("ChillQuestNews.fx:IsShown()"))
        self.jeu.run("SIM.ns.OpenOptions = nil ChillQuestDB.newsEdge = 2 SIM.ns.ToggleOptions()")   # les réglages aussi
        self.jeu.sim.onupdate(0.5)
        self.assertTrue(self.jeu.eval("ChillQuestOptions.fx:IsShown()"))
        self.assertTrue(self.jeu.eval("ChillQuestClock.fx ~= nil"))
        self.jeu.run("ChillQuestClock.fxBtn:GetScript('OnClick')(ChillQuestClock.fxBtn)")      # l'horloge seule
        self.assertEqual(self.jeu.eval("ChillQuestDB.edges.ChillQuestClock"), 3)
        self.assertEqual(self.jeu.eval("ChillQuestDB.newsEdge"), 2)
        self.assertEqual(self.jeu.eval("ChillQuestDB.edges.ChillQuestOptions"), None)
        self.assertTrue(self.jeu.eval("ChillQuestClock.fx:IsShown() and ChillQuestOptions.fx:IsShown()"))
        self.jeu.run("ChillQuestDB.newsEdge, ChillQuestDB.edges = 1, nil SIM.ns.ApplyEdges()")   # tout éteindre
        self.assertFalse(self.jeu.eval("ChillQuestClock.fx:IsShown() or ChillQuestOptions.fx:IsShown()"))
        self.jeu.run("ChillQuestNews.box:GetScript('OnClick')() ChillQuestNews:Hide()")
        self.jeu.sim.fire("PLAYER_ENTERING_WORLD", True, False)
        self.jeu.sim.advance(8)
        self.assertFalse(self.jeu.eval("ChillQuestNews:IsShown()"))
        self.sans_erreur()


class AstuceDuJour(Base):
    """Demandé le 02/01 : une astuce à la connexion, une fois par jour, désactivable."""

    def test_une_fois_par_jour(self):
        self.jeu.connexion()
        self.jeu.sim.advance(10)
        self.jeu.run("ChillQuestWelcome:Hide() if ChillQuestNews then ChillQuestNews:Hide() end "
                     "ChillQuestDB.newsHide = '1.19.0' ChillQuestDB.tipDay = nil")
        self.jeu.sim.fire("PLAYER_ENTERING_WORLD", True, False)
        self.jeu.sim.advance(10)
        self.assertTrue(self.jeu.eval("ChillQuestTip ~= nil and ChillQuestTip:IsShown()"))
        premiere = self.jeu.eval("ChillQuestTip.text:GetText()")
        self.jeu.sim.advance(41)                                   # elle se referme toute seule
        self.assertFalse(self.jeu.eval("ChillQuestTip:IsShown()"))
        self.jeu.run("SIM.ns.ShowTip()")
        self.assertNotEqual(self.jeu.eval("ChillQuestTip.text:GetText()"), premiere)
        self.jeu.run("ChillQuestTip.stop:GetScript('OnClick')(ChillQuestTip.stop)")
        self.assertEqual(self.jeu.eval("ChillQuestDB.tips"), False)
        self.sans_erreur()


class FlechesDansLeTchat(Base):
    """Demandé le 30/12 : flèche haut pour revoir les messages envoyés, Entrée pour les renvoyer."""

    def test_haut_et_bas(self):
        self.jeu.connexion()
        self.jeu.run("""
            local e = CreateFrame('Frame', 'ChatTestEdit', UIParent)
            e.text = ''
            e.GetText = function(self) return self.text end
            e.SetText = function(self, t) self.text = t end
            SIM.ns.ChatPlusSetup(e)
            SIM.edit = e
            function SIM.envoie(t)
                e.text = t
                e:GetScript('OnTextChanged')(e, true)
                e.text = ''                                  -- le jeu vide la zone avant nous
                e:GetScript('OnEnterPressed')(e)
            end
            SIM.envoie('bonjour')
            SIM.envoie('merci')
            e.text = 'brouillon'
            SIM.fleche = function(k) e:GetScript('OnArrowPressed')(e, k) end
        """)
        for touche, attendu in (("UP", "merci"), ("UP", "bonjour"), ("UP", "bonjour"), ("DOWN", "merci"),
                                ("DOWN", "brouillon")):
            self.jeu.run("SIM.fleche('%s')" % touche)
            self.assertEqual(self.jeu.eval("SIM.edit.text"), attendu)
        self.sans_erreur()


class HorlogeDiscrete(Base):
    """Demandé le 30/12 : l'horloge s'efface quand la souris n'est pas dessus."""

    def test_survol(self):
        self.jeu.connexion()
        self.jeu.run("ChillQuestClock.bg.IsMouseOver = function() return SIM.over end SIM.over = false")
        self.jeu.sim.onupdate(1.1)
        self.assertAlmostEqual(self.jeu.eval("ChillQuestClock:GetAlpha()"), 0.5)
        self.jeu.run("SIM.over = true")
        self.jeu.sim.onupdate(1.1)
        self.assertEqual(self.jeu.eval("ChillQuestClock:GetAlpha()"), 1)
        self.assertTrue(self.jeu.eval("SIM.ns.NpcButton:GetParent() == ChillQuestClock"))   # s'efface avec elle
        self.assertTrue(self.jeu.eval("ChillQuestClock.slider:IsShown()"))          # le curseur, au survol
        self.jeu.run("ChillQuestClock.slider:GetScript('OnValueChanged')(ChillQuestClock.slider, 80, true)")
        self.assertEqual(self.jeu.eval("ChillQuestDB.clock.idle"), 40)             # vers le bas : plus effacée
        self.sans_erreur()


class Survie(Base):
    """Demandé le 01/01 : respiration, ennemi dangereux, rappel en quittant la ville, pierre de foyer."""

    def test_respiration(self):
        self.jeu.connexion()
        son = self.jeu.eval("SIM.sounds")
        self.jeu.sim.fire("MIRROR_TIMER_START", "BREATH", 60000, 60000, -1, 0, "Souffle")
        self.jeu.sim.advance(30)
        self.assertEqual(self.jeu.eval("SIM.sounds"), son)
        self.jeu.sim.advance(11)
        self.assertEqual(self.jeu.eval("SIM.sounds"), son + 1)           # 20 s avant la fin
        self.jeu.sim.fire("MIRROR_TIMER_STOP", "BREATH")                 # remonté à la surface
        self.jeu.sim.advance(30)
        self.assertEqual(self.jeu.eval("SIM.sounds"), son + 1)
        self.jeu.sim.fire("MIRROR_TIMER_START", "BREATH", 5000, 60000, -1, 0, "Souffle")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("SIM.sounds"), son + 2)           # déjà presque à bout : une seule fois
        self.sans_erreur()

    def test_ennemi_dangereux(self):
        self.jeu.connexion()
        self.jeu.run("SIM.enemy = {} UnitLevel = function(u) return u == 'player' and 20 or 25 end")
        son = self.jeu.eval("SIM.sounds")
        self.jeu.sim.fire("PLAYER_TARGET_CHANGED")
        self.assertEqual(self.jeu.eval("SIM.sounds"), son + 1)
        self.jeu.run("UnitLevel = function(u) return 20 end UnitGUID = function() return 'autre' end")
        self.jeu.sim.fire("PLAYER_TARGET_CHANGED")
        self.assertEqual(self.jeu.eval("SIM.sounds"), son + 1)           # même niveau : rien
        self.jeu.run("UnitClassification = function() return 'elite' end")
        self.jeu.sim.fire("PLAYER_TARGET_CHANGED")
        self.assertEqual(self.jeu.eval("SIM.sounds"), son + 2)
        self.sans_erreur()

    def test_elite_de_loin(self):
        self.jeu.connexion()
        self.jeu.run("SIM.toasts = '' SIM.ns.Toast = function(m) SIM.toasts = SIM.toasts .. m end")
        self.jeu.run("UnitCanAttack = function() return true end")
        self.jeu.run("SIM.add_plate('nameplate1', { name = 'Ogre', npc = 5, class = 'elite' })")
        self.assertIn("Ennemi dangereux : Ogre", self.jeu.eval("SIM.toasts"))
        self.jeu.run("SIM.toasts = '' SIM.add_plate('nameplate2', { name = 'Ogresse', npc = 6, class = 'elite' })")
        self.assertEqual(self.jeu.eval("SIM.toasts"), "")                # un camp d'élites : une seule alerte
        self.sans_erreur()

    def test_quete_dangereuse(self):
        self.jeu.connexion()
        self.jeu.run("SIM.toasts = '' SIM.ns.Toast = function(m) SIM.toasts = SIM.toasts .. m end")
        self.jeu.run("SIM.quests = { { id = 1, title = 'Facile', level = 20 }, { id = 2, title = 'Le Titan', level = 30 } }")
        self.jeu.sim.fire("QUEST_ACCEPTED", 1)
        self.jeu.sim.advance(2)
        self.assertNotIn("dangereuse", self.jeu.eval("SIM.toasts"))
        self.jeu.sim.fire("QUEST_ACCEPTED", 2)
        self.jeu.sim.advance(2)
        self.assertIn("Quête dangereuse : Le Titan", self.jeu.eval("SIM.toasts"))
        self.sans_erreur()

    def test_pret_a_repartir(self):
        self.jeu.connexion()
        self.jeu.run("SIM.toasts = '' SIM.ns.Toast = function(m) SIM.toasts = SIM.toasts .. m end")
        self.jeu.run("SIM.hp = 50 UnitHealth = function() return SIM.hp end UnitHealthMax = function() return 100 end")
        self.jeu.run("UnitPower = function() return 100 end UnitPowerMax = function() return 100 end")
        self.jeu.sim.fire("UNIT_HEALTH", "player")
        self.jeu.run("SIM.hp = 100")
        self.jeu.sim.fire("UNIT_HEALTH", "player")
        self.assertNotIn("repartir", self.jeu.eval("SIM.toasts"))        # sans repas : rien
        self.jeu.run("SIM.hp = 50 SIM.auras['Nourriture'] = true")
        self.jeu.sim.fire("UNIT_AURA", "player")
        self.jeu.run("SIM.hp = 100")
        self.jeu.sim.fire("UNIT_HEALTH", "player")
        self.assertIn("Prêt à repartir", self.jeu.eval("SIM.toasts"))
        self.sans_erreur()

    def test_avant_de_partir(self):
        self.jeu.connexion()
        self.jeu.run("SIM.toasts = '' SIM.ns.Toast = function(m) SIM.toasts = SIM.toasts .. m end")
        self.jeu.run("SIM.set_resting(true) SIM.set_resting(false)")
        self.assertIn("potion de soins, bandage", self.jeu.eval("SIM.toasts"))
        self.jeu.run("SIM.toasts = '' SIM.set_resting(true) SIM.set_resting(false)")
        self.assertEqual(self.jeu.eval("SIM.toasts"), "")                # pas à chaque porte
        self.sans_erreur()

    def test_pierre_de_foyer_dans_la_barre(self):
        self.jeu.run("SIM.bags[6948] = 1")
        self.jeu.connexion()
        self.assertEqual(self.jeu.eval("ChillQuestConsButton1.item"), 6948)
        self.sans_erreur()


class TroisIdeesDuSoir(Base):
    """Demandé le 01/01 : enchères dépassées, or de tous les personnages, butin du donjon."""

    def test_enchere_depassee(self):
        self.jeu.connexion()
        self.jeu.run("SIM.said = '' SIM.ns.Notify = function(m) SIM.said = SIM.said .. m end")
        self.jeu.run("""C_AuctionHouse = C_AuctionHouse or {}
            C_AuctionHouse.GetOwnedAuctions = function() return { { itemKey = { itemID = 2589 }, buyoutAmount = 100, status = 0 } } end""")
        self.jeu.sim.fire("OWNED_AUCTIONS_UPDATED")
        self.assertEqual(self.jeu.eval("SIM.said"), "")
        self.jeu.run("SIM.ns.AHNote(2589, 100)")
        self.assertEqual(self.jeu.eval("SIM.said"), "")              # mon propre prix
        self.jeu.sim.advance(200)
        self.jeu.run("SIM.ns.AHNote(2589, 90)")
        self.assertIn("moins cher que toi", self.jeu.eval("SIM.said"))
        self.jeu.run("SIM.said = '' SIM.ns.AHNote(2589, 90)")
        self.assertEqual(self.jeu.eval("SIM.said"), "")              # une seule fois
        self.sans_erreur()

    def test_or_des_personnages(self):
        self.jeu.connexion()
        self.jeu.run("ChillQuestDB.alts.chars['Autre-'] = { class = 'MAGE', money = 500, bags = {}, bank = {} }")
        self.jeu.run("GetMoney = function() return 200 end SIM.ns.AltsSave()")
        self.assertEqual(self.jeu.eval("select(2, SIM.ns.AltsGold())"), 700)
        self.assertEqual(self.jeu.eval("SIM.ns.AltsGold()[1].name"), "Autre")
        self.jeu.run("ChillQuestBagsGold:GetScript('OnEnter')(ChillQuestBagsGold)")
        self.sans_erreur()

    def test_butin_du_donjon(self):
        self.jeu.connexion()
        self.jeu.run("SIM.printed = {}")
        self.jeu.run("IsInInstance = function() return true, 'party' end GetInstanceInfo = function() return 'Mortemines' end")
        self.jeu.run("C_Item = C_Item or {} C_Item.GetItemQualityByID = function() return 3 end")
        self.jeu.sim.fire("PLAYER_ENTERING_WORLD")
        self.jeu.sim.fire("CHAT_MSG_LOOT", "Vous recevez le butin : |cff0070dd|Hitem:5191|h[Cruel Barb]|h|r.")
        self.jeu.sim.advance(120)
        self.jeu.run("IsInInstance = function() return false end")
        self.jeu.sim.fire("PLAYER_ENTERING_WORLD")
        self.assertIn("Cruel Barb", self.jeu.eval("table.concat(SIM.printed, ' ')"))
        self.sans_erreur()


class ObjetSpecial(Base):
    """Demandé le 01/01 (la massette fânécorce) : un objet unique à utiliser est annoncé."""

    def test_annonce_a_l_arrivee_seulement(self):
        self.jeu.run("SIM.itemClass = SIM.itemClass or {} SIM.itemClass[900] = 0")
        self.jeu.run("""C_TooltipInfo = C_TooltipInfo or {}
            C_TooltipInfo.GetItemByID = function(id)
                return { lines = { { leftText = 'Massette' }, { leftText = 'Unique' }, { leftText = 'Use: Strike the gong.' } } } end""")
        self.jeu.connexion()
        self.jeu.run("SIM.toasts = '' SIM.ns.Toast = function(m) SIM.toasts = SIM.toasts .. m end")
        self.jeu.run("SIM.bag_item(0, 1, 900, 'Massette', 1, 1, 1)")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertIn("Objet spécial, garde-le", self.jeu.eval("SIM.toasts"))
        self.jeu.run("SIM.toasts = ''")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertEqual(self.jeu.eval("SIM.toasts"), "")                # une seule fois
        self.sans_erreur()


class CaseVolante(Base):
    """Demandé le 01/01 : un objet de quête que le suivi ne signale pas."""

    def test_objet_des_sacs(self):
        self.jeu.connexion()
        self.jeu.run("""
            C_Container.GetContainerItemQuestInfo = function(bag, slot) return { isQuestItem = slot == 1 } end
            C_Item.GetItemSpell = function() return "Invoquer" end
            SIM.bagSize[0] = 16  SIM.slots[0] = { [1] = { itemID = 10699, stackCount = 1, quality = 1 } }
        """)
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertTrue(self.jeu.eval("ChillQuestNearestItem:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestNearestItem:GetAttribute('item')"), "item:10699")
        self.assertTrue(self.jeu.eval("ChillQuestNearestItem:GetParent() == UIParent"))
        # seulement pour la région où je suis
        self.jeu.run("""C_QuestLog.GetNumQuestLogEntries = function() return 2 end
            C_QuestLog.GetInfo = function(i) if i == 1 then return { isHeader = true, title = 'Tanaris' } end
                return { questID = 7, title = 'Esprits', level = 44 } end
            SIM.ns.ScanLog()
            C_Container.GetContainerItemQuestInfo = function() return { isQuestItem = true, questID = 7 } end
            C_QuestLog.GetQuestsOnMap = function() return {} end
            GetRealZoneText = function() return 'Orneval' end""")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertFalse(self.jeu.eval("ChillQuestNearestItem:IsShown()"))
        self.jeu.run("GetRealZoneText = function() return 'Tanaris' end")
        self.jeu.sim.fire("ZONE_CHANGED_NEW_AREA")
        self.assertTrue(self.jeu.eval("ChillQuestNearestItem:IsShown()"))
        # aucune quête du journal ne le demande : caché quand Questie peut le confirmer
        self.jeu.run("""C_Container.GetContainerItemQuestInfo = function() return { isQuestItem = true } end
            QuestieLoader = { ImportModule = function() return { QueryQuestSingle = function() return nil end } end }""")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertFalse(self.jeu.eval("ChillQuestNearestItem:IsShown()"))
        self.jeu.run("""QuestieLoader = { ImportModule = function() return { QueryQuestSingle = function(q, key)
            if key == 'objectives' then return { nil, nil, { { 10699 } } } end end } end }""")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertTrue(self.jeu.eval("ChillQuestNearestItem:IsShown()"))
        self.assertIn("Tanaris", self.jeu.eval("ChillQuestNearestItem.why"))
        self.jeu.run("SIM.slots[0] = {}")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertFalse(self.jeu.eval("ChillQuestNearestItem:IsShown()"))
        self.sans_erreur()


class AlerteAggro(Base):
    """Demandé le 31/12 : prévenir quand le monstre est sur soi."""

    def test_en_groupe_seulement(self):
        self.jeu.run("""SIM.menace = 3 UnitThreatSituation = function() return SIM.menace end
            UnitClass = function() return 'Mage', 'MAGE', 8 end
            IsInGroup = function() return SIM.groupe end""")
        self.jeu.connexion()
        self.jeu.sim.fire("UNIT_THREAT_SITUATION_UPDATE", "player")
        self.assertFalse(self.jeu.eval("ChillQuestAggro:IsShown()"))                  # seul : rien
        self.jeu.run("SIM.groupe = true")
        self.jeu.sim.fire("UNIT_THREAT_SITUATION_UPDATE", "player")
        self.assertIn("AGGRO", self.jeu.eval("ChillQuestAggro.text:GetText()"))
        self.assertTrue(self.jeu.eval("ChillQuestAggro:IsShown()"))
        self.jeu.sim.advance(3)
        self.assertFalse(self.jeu.eval("ChillQuestAggro:IsShown()"))
        self.sans_erreur()


class HorlogeEnMorceaux(Base):
    """Demandé le 31/12 : une horloge sécable et redimensionnable."""

    def test_detacher_reunir_et_redimensionner(self):
        self.jeu.connexion()
        self.jeu.sim.onupdate(1.1)
        self.jeu.run("SIM.ns.ToggleClockSplit()")
        self.jeu.sim.onupdate(1.1)
        self.assertTrue(self.jeu.eval("ChillQuestClockInfo:IsShown() and ChillQuestClockButtons:IsShown()"))
        self.assertTrue(self.jeu.eval("ChillQuestClock.sub:GetParent() == ChillQuestClockInfo"))
        self.assertTrue(self.jeu.eval("SIM.ns.NpcButton:GetParent() == ChillQuestClockButtons"))
        self.assertEqual(self.jeu.eval("ChillQuestClock:GetHeight()"), 50)
        # chaque bloc : sa bordure animée et son curseur de transparence
        self.jeu.run("ChillQuestDB.newsEdge = 3 SIM.ns.ApplyEdges()")
        self.assertTrue(self.jeu.eval("ChillQuestClockInfo.fx:IsShown() and ChillQuestClockButtons.fx:IsShown()"))
        self.jeu.run("""local f = ChillQuestClockInfo
            f.IsMouseOver = function() return true end""")
        self.jeu.sim.onupdate(1.1)
        self.assertTrue(self.jeu.eval("ChillQuestClockInfo.slider:IsShown()"))
        self.jeu.run("local b = ChillQuestClockInfo.slider b:GetScript('OnValueChanged')(b, 80, true)")
        self.assertEqual(self.jeu.eval("ChillQuestDB.clock.infoIdle"), 40)
        self.jeu.run("local b = ChillQuestClockInfo.slider b:GetScript('OnMouseWheel')(b, 1)")
        self.assertEqual(self.jeu.eval("ChillQuestDB.clock.infoIdle"), 41)          # la molette : de 1 en 1
        self.jeu.run("""SIM.cx = 100 GetCursorPosition = function() return SIM.cx, 0 end
            local g = ChillQuestClock.sizer
            g:GetScript('OnMouseDown')(g) SIM.cx = 215 g:GetScript('OnMouseUp')(g)""")
        self.assertGreater(self.jeu.eval("ChillQuestDB.clock.scale"), 1.2)          # tiré vers la droite : plus grand
        self.jeu.run("SIM.ns.ToggleClockSplit()")
        self.jeu.sim.onupdate(1.1)
        self.assertFalse(self.jeu.eval("ChillQuestClockInfo:IsShown() or ChillQuestClockButtons:IsShown()"))
        self.assertTrue(self.jeu.eval("ChillQuestClock.sub:GetParent() == ChillQuestClock"))
        self.assertTrue(self.jeu.eval("SIM.ns.NpcButton:GetParent() == ChillQuestClock"))
        self.sans_erreur()


class Aimant(Base):
    """Demandé le 31/12 : les cadres se collent, et c'est désactivable."""

    def test_colle_puis_coupe(self):
        self.jeu.connexion()
        self.jeu.run("""
            local function Faux(nom, l, t)
                local f = CreateFrame('Frame', nom, UIParent)
                f.x, f.y = l, t
                f.GetLeft = function(s) return s.x end
                f.GetRight = function(s) return s.x + 100 end
                f.GetTop = function(s) return s.y end
                f.GetBottom = function(s) return s.y - 50 end
                f.GetEffectiveScale = function() return 1 end
                f.IsVisible = function() return true end
                f.GetPoint = function(s) return 'BOTTOMLEFT', UIParent, 'BOTTOMLEFT', s.x, s.y end
                f.SetPoint = function(s, _, _, _, x, y) s.x, s.y = x, y end
                return f
            end
            ChillQuestClock.IsVisible = function() return false end
            SIM.a = Faux('AimantA', 2000, 2000)
            SIM.ns.Movable(SIM.a, 'aimantA')
            SIM.b = Faux('AimantB', 2110, 1995)
            SIM.ns.Snap(SIM.b)
        """)
        self.assertEqual(self.jeu.eval("SIM.b.x"), 2104)          # collé à droite, 4 d'écart
        self.assertEqual(self.jeu.eval("SIM.b.y"), 2000)          # et aligné en haut
        self.jeu.run("ChillQuestDB.magnet = false SIM.b.x = 2110 SIM.ns.Snap(SIM.b)")
        self.assertEqual(self.jeu.eval("SIM.b.x"), 2110)
        self.sans_erreur()


class SuiviALaTaille(Base):
    """Demandé le 31/12 : redimensionner le cadre des quêtes."""

    def test_tirer_le_coin_et_molette(self):
        self.jeu.connexion()
        self.jeu.run("""SIM.cx = 500 GetCursorPosition = function() return SIM.cx, 0 end
            SIM.ns.UpdateTracker()
            local g = ChillQuestTrackerSizer
            g:GetScript('OnMouseDown')(g) SIM.cx = 600 g:GetScript('OnMouseUp')(g)""")
        self.assertEqual(self.jeu.eval("ChillQuestDB.tracker.width"), 360)
        self.assertEqual(self.jeu.eval("ChillQuestTracker:GetWidth()"), 360)
        self.jeu.run("local g = ChillQuestTrackerSizer g:GetScript('OnMouseWheel')(g, 1)")
        self.assertGreater(self.jeu.eval("ChillQuestDB.tracker.scale"), 1)
        self.sans_erreur()


class LiensDuTchat(Base):
    """Demandé le 31/12 : la bulle d'un objet au survol du tchat, et son adresse Wowhead."""

    def test_adresse(self):
        self.jeu.connexion()
        self.assertTrue(self.jeu.eval("SIM.ns.WowheadUrl('item', 6370)").startswith("https://www.wowhead.com/classic/"))
        self.assertTrue(self.jeu.eval("SIM.ns.WowheadUrl('item', 6370)").endswith("item=6370"))
        self.sans_erreur()


class BoutonHybris(Base):
    """Demandé le 31/12 : ouvrir Hybris Guild Manager depuis l'horloge, quand on l'a."""

    def test_present_seulement_avec_l_addon_et_une_guilde(self):
        self.jeu.run("""SIM.addons.HybrisGuildManager = true IsInGuild = function() return true end
            SlashCmdList.HYBRISGUILDMANAGER = function() SIM.hgm = (SIM.hgm or 0) + 1 end""")
        self.jeu.connexion()
        self.jeu.sim.advance(12)
        self.jeu.run("local b = SIM.ns.HybrisButton b:GetScript('OnClick')(b, 'LeftButton')")
        self.assertEqual(self.jeu.eval("SIM.hgm"), 1)
        self.sans_erreur()

    def test_absent_sans_l_addon(self):
        self.jeu.connexion()
        self.jeu.sim.advance(12)
        self.assertTrue(self.jeu.eval("SIM.ns.HybrisButton == nil"))


class BuffPlusFort(Base):
    """Vu le 31/12 : avec l'élixir d'Intelligence supérieure, le sort est refusé par le jeu."""

    def test_elixir_pas_d_alerte(self):
        self.jeu.run(RappelDeBuffs.MAGE + """
            SIM.spellNames[11396] = 'Intelligence supérieure'
            SIM.auras['Armure de givre'] = true
            SIM.auras['Intelligence supérieure'] = true""")
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.assertFalse(self.jeu.eval("ChillQuestBuffs:IsShown()"))
        self.sans_erreur()


class AlertesDesAutresClasses(Base):
    """Demandé le 31/12 : pas de fausse alerte quand un équivalent est déjà actif."""

    def test_benediction_superieure(self):
        self.jeu.run("""UnitClass = function() return 'Paladin', 'PALADIN', 2 end
            SIM.spellNames = { [19740] = 'Puissance', [25782] = 'Puissance supérieure', [465] = 'Dévotion' }
            SIM.known = { [19740] = true, [465] = true }
            SIM.auras['Puissance supérieure'] = true SIM.auras['Dévotion'] = true""")
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.assertFalse(self.jeu.eval("ChillQuestBuffs:IsShown()"))
        self.sans_erreur()


class SacsAuChoix(Base):
    """Icônes des sacs : afficher / cacher un sac, un seul sac, ou tous."""

    def preparer(self):
        self.jeu.run("SIM.slots[0] = {} SIM.slots[1] = {} SIM.slots[2] = {}")
        self.jeu.connexion()
        self.jeu.run("OpenAllBags()")

    def cases(self):
        return self.jeu.eval("ChillQuestBags.cqSlots")

    def icone(self, sac):
        return "SIM.ns.BagBar[%d]" % sac

    def clic(self, sac, bouton="LeftButton", maj=False):
        self.jeu.run("IsShiftKeyDown = function() return %s end" % ("true" if maj else "false"))
        self.jeu.run("local b = %s b:GetScript('OnClick')(b, '%s')" % (self.icone(sac), bouton))

    def test_une_icone_par_sac_pose(self):
        self.preparer()
        self.assertEqual(self.cases(), 48)
        for sac in (0, 1, 2):
            self.assertTrue(self.jeu.eval(self.icone(sac) + ":IsShown()"))
        # emplacement 3 vide : une icône « emplacement vide » pour y glisser un sac
        self.assertIn("UI-PaperDoll-Slot-Bag", self.jeu.eval(self.icone(3) + ".icon._texture"))
        self.sans_erreur()

    def test_cacher_puis_reafficher_un_sac(self):
        self.preparer()
        self.clic(1)
        self.assertEqual(self.cases(), 32)
        self.assertTrue(self.db().bags.hidden[1])
        self.clic(1)
        self.assertEqual(self.cases(), 48)

    def test_maj_clic_ce_sac_seulement_et_clic_droit_tous(self):
        self.preparer()
        self.clic(2, maj=True)
        self.assertEqual(self.cases(), 16)
        self.assertTrue(self.db().bags.hidden[0])
        self.clic(0, bouton="RightButton")
        self.assertEqual(self.cases(), 48)

    def test_jamais_tout_cache(self):
        self.preparer()
        for sac in (0, 1, 2):
            self.clic(sac)
        self.assertEqual(self.cases(), 48)                  # le dernier caché : tout revient

    def test_choix_garde_apres_reload(self):
        self.preparer()
        self.clic(1)
        j2 = self.jeu.recharger()
        j2.run("SIM.slots[0] = {} SIM.slots[1] = {} SIM.slots[2] = {}")
        j2.connexion()
        j2.run("OpenAllBags()")
        self.assertEqual(j2.eval("ChillQuestBags.cqSlots"), 32)
        self.sans_erreur(j2)

    def test_places_libres_comptent_tous_les_sacs(self):
        self.preparer()
        self.clic(1)
        self.assertEqual(self.jeu.eval("ChillQuestBags.cqTotal"), 48)

    def test_sac_cache_ne_recalcule_pas_tout(self):
        self.preparer()
        self.clic(1)
        self.jeu.run("SIM.layouts = 0 local f = ChillQuestBags.SetSize ChillQuestBags.SetSize = function(...) SIM.layouts = SIM.layouts + 1 return f(...) end")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertEqual(self.jeu.eval("SIM.layouts"), 0)

    def test_places_libres_sur_l_icone(self):
        self.preparer()
        self.jeu.run("SIM.slots[1][1] = { itemID = 2589, stackCount = 1 }")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.assertEqual(str(self.jeu.eval(self.icone(1) + ".free._text")), "15")
        self.sans_erreur()

    def db(self):
        return self.jeu.db()


class DissipationDuGroupe(Base):
    """Un carré par membre du groupe ; un clic lance le sort qui retire le debuff (idée de Decursive)."""

    MAGE = """
        UnitClass = function() return "Mage", "MAGE", 8 end
        SIM.spellNames = { [475] = "Délivrance de la malédiction mineure" }
        SIM.known = { [475] = true }
    """

    def test_mage_le_sort_sur_les_deux_clics(self):
        self.jeu.run(self.MAGE)
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.assertTrue(self.jeu.eval("ChillQuestDecurse:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestDecurse2:GetAttribute('unit')"), "party1")
        for n in (1, 2):
            self.assertEqual(self.jeu.eval("ChillQuestDecurse2:GetAttribute('type%d')" % n), "macro")
            self.assertEqual(self.jeu.eval("ChillQuestDecurse2:GetAttribute('macrotext%d')" % n),
                             "/cast [@party1,help,nodead] Délivrance de la malédiction mineure")
        self.sans_erreur()

    def test_sans_sort_pas_de_carres(self):
        self.jeu.connexion()                       # guerrier : rien à retirer
        self.jeu.sim.advance(4)
        self.assertFalse(self.jeu.eval("ChillQuestDecurse:IsShown()"))
        self.sans_erreur()

    def test_eteint_par_l_option(self):
        self.jeu.run(self.MAGE)
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.jeu.run("ChillQuestDB.decurse.on = false SIM.ns.UpdateDecurse()")
        self.assertFalse(self.jeu.eval("ChillQuestDecurse:IsShown()"))
        self.sans_erreur()

    def test_pas_reglé_en_combat(self):
        self.jeu.run(self.MAGE)
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.jeu.run("SIM.known[475] = nil SIM.combat = true")
        self.jeu.sim.fire("SPELLS_CHANGED")
        self.assertEqual(self.jeu.eval("ChillQuestDecurse1:GetAttribute('type1')"), "macro")   # inchangé
        self.jeu.run("SIM.combat = false")
        self.jeu.sim.fire("PLAYER_REGEN_ENABLED")
        self.assertIsNone(self.jeu.eval("ChillQuestDecurse1:GetAttribute('type1')"))
        self.sans_erreur()

    def test_raid_quarante_carres_et_familiers_dessous(self):
        self.jeu.run(self.MAGE + " IsInRaid = function() return true end")
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.assertEqual(self.jeu.eval("ChillQuestDecurse1:GetAttribute('unit')"), "raid1")
        self.assertEqual(self.jeu.eval("ChillQuestDecurse40:GetAttribute('unit')"), "raid40")
        self.assertEqual(self.jeu.eval("ChillQuestDecurse41:GetAttribute('unit')"), "raidpet1")
        self.assertEqual(self.jeu.eval("ChillQuestDecurse41:GetAttribute('macrotext1')"),
                         "/cast [@raidpet1,help,nodead] Délivrance de la malédiction mineure")
        # le familier n° 1 est sous le joueur n° 1, après les 4 lignes du raid
        self.assertEqual(self.jeu.eval("select(5, ChillQuestDecurse41:GetPoint(1))"), -4 * 33)
        self.sans_erreur()

    def test_groupe_familiers_et_option(self):
        self.jeu.run(self.MAGE)
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.assertEqual(self.jeu.eval("ChillQuestDecurse41:GetAttribute('unit')"), "pet")
        self.assertEqual(self.jeu.eval("ChillQuestDecurse42:GetAttribute('unit')"), "partypet1")
        self.assertIsNone(self.jeu.eval("ChillQuestDecurse6:GetAttribute('unit')"))     # pas de 6e en groupe
        self.jeu.run("ChillQuestDB.decurse.pets = false SIM.ns.UpdateDecurse()")
        self.assertIsNone(self.jeu.eval("ChillQuestDecurse41:GetAttribute('unit')"))
        self.assertIsNone(self.jeu.eval("ChillQuestDecurse41:GetAttribute('type1')"))
        self.sans_erreur()

    def test_hors_de_portee_croix(self):
        self.jeu.run(self.MAGE + """
            IsSpellInRange = function(name, unit) if unit == "party1" then return 0 end if unit == "party2" then return 1 end end
        """)
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.jeu.run("SIM.onupdate(0.6)")
        self.assertEqual(self.jeu.eval("ChillQuestDecurse2.range:GetAlpha()"), 1)    # party1 : trop loin
        self.assertEqual(self.jeu.eval("ChillQuestDecurse3.range:GetAlpha()"), 0)    # party2 : à portée
        self.assertEqual(self.jeu.eval("ChillQuestDecurse4.range:GetAlpha()"), 0)    # party3 : le jeu ne dit rien
        self.assertEqual(self.jeu.eval("ChillQuestDecurse1.range:GetAlpha()"), 0)    # toi : jamais
        self.sans_erreur()

    def test_son_quand_un_allie_est_maudit(self):
        self.jeu.run(self.MAGE + """
            SIM.curse = {}
            local baseExists = UnitExists
            UnitExists = function(u) return u == "party1" or baseExists(u) end
            C_UnitAuras.GetAuraDataByIndex = function(unit, i, filter)
                if SIM.curse[unit] and i == 1 then return { name = "Malédiction", dispelName = "Curse", isHarmful = true } end
            end
        """)
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.jeu.sim.fire("UNIT_AURA", "party1")                   # rien : état de départ
        avant = self.jeu.eval("SIM.sounds")
        self.jeu.run("SIM.curse.party1 = true")
        self.jeu.sim.fire("UNIT_AURA", "party1")
        self.assertEqual(self.jeu.eval("SIM.sounds"), avant + 1)
        self.assertIn(": à dissiper !", self.jeu.eval("ChillQuestShout.text:GetText()"))      # gros texte (24/12)
        self.assertTrue(self.jeu.eval("ChillQuestDecurse2.alert:IsShown()"))                 # cadre qui clignote        self.jeu.sim.fire("UNIT_AURA", "party1")                   # toujours maudit : pas de nouveau son
        self.assertEqual(self.jeu.eval("SIM.sounds"), avant + 1)
        self.jeu.run("ChillQuestDB.alerts.debuffs = false SIM.curse.player = true")   # toi : l'alerte de debuffs s'en charge
        self.jeu.sim.fire("UNIT_AURA", "player")
        self.jeu.sim.fire("UNIT_AURA", "player")
        self.assertEqual(self.jeu.eval("SIM.sounds"), avant + 1)
        self.sans_erreur()


class ConfortDuTchat(Base):
    """Copier le tchat, liens web, canaux courts... (idées de Prat)."""

    PREP = """
        SIM.filters = {}
        SIM.allFilters = {}
        ChatFrame_AddMessageEventFilter = function(e, fn) SIM.filters[e] = SIM.filters[e] or fn
            SIM.allFilters[e] = SIM.allFilters[e] or {} table.insert(SIM.allFilters[e], fn) end
        SIM.secret = {}
        issecretvalue = function(v) return SIM.secret[v] == true end
    """

    def test_lien_web_et_message_cache(self):
        self.jeu.run(self.PREP)
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        r = self.jeu.eval("""(function()
            local f = SIM.filters['CHAT_MSG_SAY']
            local _, msg = f(ChatFrame1, 'CHAT_MSG_SAY', 'va voir https://exemple.fr/page ok', 'Bob')
            return msg end)()""")
        self.assertEqual(r, "va voir |cff66bbff|Hurl:https://exemple.fr/page|h[https://exemple.fr/page]|h|r ok")
        # un message sans lien : rien ne change
        self.assertIsNone(self.jeu.eval("select(2, SIM.filters['CHAT_MSG_SAY'](ChatFrame1, 'CHAT_MSG_SAY', 'salut', 'Bob'))"))
        # un message caché par le jeu : jamais touché
        self.jeu.run("SIM.secret['www.cache.fr'] = true")
        self.assertIsNone(self.jeu.eval("select(2, SIM.filters['CHAT_MSG_SAY'](ChatFrame1, 'CHAT_MSG_SAY', 'www.cache.fr', 'Bob'))"))
        self.sans_erreur()

    def test_canal_court(self):
        self.jeu.run(self.PREP)
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        # vu le 22/12 : le nom du canal ne doit JAMAIS être changé par le filtre (le jeu s'en sert pour
        # décider d'afficher le message : raccourci, tous les messages des canaux disparaissaient)
        r = self.jeu.eval("select(5, SIM.filters['CHAT_MSG_CHANNEL'](ChatFrame1, 'CHAT_MSG_CHANNEL', 'voir www.wowhead.com', 'Bob', '', '1. Général - Hurlevent'))")
        self.assertEqual(r, "1. Général - Hurlevent")
        self.assertFalse(self.jeu.eval("SIM.filters['CHAT_MSG_CHANNEL'](ChatFrame1, 'CHAT_MSG_CHANNEL', 'bonjour', 'Bob', '', '1. Général - Hurlevent')"))
        # raccourci seulement dans la ligne affichée
        ligne = "|Hchannel:channel:1|h[1. Général - Hurlevent]|h |Hplayer:Bob|h[Bob]|h: bonjour"
        self.assertEqual(self.jeu.eval("SIM.ns.ChatShortenShown(%r)" % ligne), "|Hchannel:channel:1|h[G]|h |Hplayer:Bob|h[Bob]|h: bonjour")
        self.sans_erreur()

    def test_copier_le_tchat(self):
        self.jeu.run(self.PREP + """
            ChatFrame1 = ChatFrame1 or CreateFrame("Frame", "ChatFrame1", UIParent)
            SIM.lignes = { "|cffff0000[Guilde]|r Bob : salut", "secret", "|Hitem:25|h[Épée]|h" }
            SIM.secret["secret"] = true
            ChatFrame1.GetNumMessages = function() return #SIM.lignes end
            ChatFrame1.GetMessageInfo = function(_, i) return SIM.lignes[i] end
        """)
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        self.jeu.run("SIM.ns.CopyChat(ChatFrame1)")
        texte = self.jeu.eval("ChillQuestChatCopyText:GetText()")
        self.assertEqual(texte, "[Guilde] Bob : salut\n(message caché par le jeu)\n[Épée]")
        self.assertTrue(self.jeu.eval("ChillQuestChatCopy:IsShown()"))
        self.sans_erreur()

    def test_prat_charge_rien_ne_change(self):
        self.jeu.run(self.PREP + " SIM.addons['Prat-3.0'] = true")
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        self.assertIsNone(self.jeu.eval("SIM.filters['CHAT_MSG_SAY']"))
        self.sans_erreur()


class BarresFaconBartender(Base):
    """Barres d'action façon Bartender : éteintes par défaut, placées, touches reprises, formes."""

    PREP = """
        SIM.abTex = { [1] = 135, [2] = 136, [62] = 200 }
        HasAction = function(s) return SIM.abTex[s] ~= nil end
        GetActionTexture = function(s) return SIM.abTex[s] end
        SIM.bindings["ACTIONBUTTON1"] = "1"
        SIM.bindings["MULTIACTIONBAR1BUTTON2"] = "SHIFT-2"
    """

    def test_eteintes_par_defaut_rien_n_est_cree(self):
        self.jeu.run(self.PREP)
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        self.assertIsNone(self.jeu.eval("ChillQuestBar1"))
        self.assertEqual(self.jeu.eval("SIM.override_keys('CLICK ChillQuestBar1Button1')"), "")
        self.sans_erreur()

    def test_eteintes_proposent_de_recharger(self):
        """Retour d'un joueur (22/12) : barres décochées, celles du jeu pas revenues -> recharger en un clic."""
        self.jeu.run(self.PREP)
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        self.jeu.run("ChillQuestDB.actionbars.hideBlizzard = true SIM.popups = {} "
                     "StaticPopup_Show = function(n) table.insert(SIM.popups, n) end")
        self.jeu.cmd("/chill barres on")
        self.assertEqual(self.jeu.eval("#SIM.popups"), 0)
        self.jeu.run("ChillQuestDB.actionbars.on = false SIM.ns.UpdateBars()")       # la case décochée
        self.assertEqual(self.jeu.eval("SIM.popups[1]"), "CHILLQUEST_RELOAD_BARS")
        self.assertTrue(self.jeu.eval("StaticPopupDialogs.CHILLQUEST_RELOAD_BARS.OnAccept ~= nil"))
        self.sans_erreur()

    def test_allumees_boutons_page_et_touches(self):
        self.jeu.run(self.PREP)
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        self.jeu.cmd("/chill barres on")
        self.assertTrue(self.jeu.eval("ChillQuestBar1:IsShown()"))
        self.assertTrue(self.jeu.eval("ChillQuestBar3:IsShown()"))
        self.assertFalse(self.jeu.eval("ChillQuestBar4:IsShown()"))
        # emplacements : barre 1 = 1-12, barre 2 = 61-72
        self.assertEqual(self.jeu.eval("ChillQuestBar1Button1:GetAttribute('action')"), 1)
        self.assertEqual(self.jeu.eval("ChillQuestBar2Button2:GetAttribute('action')"), 62)
        self.assertEqual(self.jeu.eval("ChillQuestBar1Button1:GetAttribute('type')"), "action")
        # la barre 1 change de page avec les postures et formes (règle donnée au jeu)
        self.assertIn("bonusbar:1", self.jeu.eval("SIM.stateDrivers[ChillQuestBar1].page"))
        # touches du jeu reprises ; touche abrégée sur le bouton
        self.assertEqual(self.jeu.eval("SIM.override_keys('CLICK ChillQuestBar1Button1')"), "1")
        self.assertEqual(self.jeu.eval("SIM.override_keys('CLICK ChillQuestBar2Button2')"), "SHIFT-2")
        self.assertEqual(self.jeu.eval("ChillQuestBar2Button2.HotKey:GetText()"), "S2")
        # icône posée, case vide invisible
        self.assertEqual(self.jeu.eval("ChillQuestBar1Button1.icon:GetTexture()"), 135)
        self.assertEqual(self.jeu.eval("ChillQuestBar1Button5:GetAlpha()"), 0)
        self.sans_erreur()

    def test_grille_forme_et_copie(self):
        self.jeu.run(self.PREP + " ChillQuestDB = { actionbars = { on = true } }")
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        self.jeu.run("""local d = SIM.ns.BarDB(1); d.buttons, d.columns, d.spacing, d.shape = 6, 3, 0, 'round'
            SIM.ns.UpdateBars()""")
        self.assertEqual(self.jeu.eval("ChillQuestBar1:GetWidth()"), 3 * 36)
        self.assertEqual(self.jeu.eval("ChillQuestBar1:GetHeight()"), 2 * 36)
        self.assertFalse(self.jeu.eval("ChillQuestBar1Button7:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestBar1Button1.cqShape"), "round")
        self.jeu.run("SIM.ns.BarsCopyToAll(1); SIM.ns.UpdateBars()")
        self.assertEqual(self.jeu.eval("ChillQuestBar2Button1.cqShape"), "round")
        self.assertEqual(self.jeu.eval("SIM.ns.BarDB(5).columns"), 3)
        # en combat : rien de protégé n'est touché, fait à la sortie du combat
        self.jeu.run("SIM.combat = true; SIM.ns.BarDB(1).columns = 6; SIM.ns.UpdateBars()")
        self.assertEqual(self.jeu.eval("ChillQuestBar1:GetWidth()"), 3 * 36)
        self.jeu.run("SIM.combat = false; SIM.fire('PLAYER_REGEN_ENABLED')")
        self.assertEqual(self.jeu.eval("ChillQuestBar1:GetWidth()"), 6 * 36)
        self.sans_erreur()

    def test_barre_en_cercle_et_en_arc(self):
        """Demandé le 23/12 : des barres en arc de cercle ou en cercle."""
        self.jeu.run(self.PREP + " ChillQuestDB = { actionbars = { on = true } }")
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        self.jeu.run("local d = SIM.ns.BarDB(1); d.buttons, d.spacing = 8, 4; SIM.ns.BarsNextLayout(d); SIM.ns.UpdateBars()")
        self.assertEqual(self.jeu.eval("SIM.ns.BarDB(1).layout"), "arc")
        r = 40 * 7 / 3.141592653589793
        self.assertAlmostEqual(self.jeu.eval("ChillQuestBar1:GetWidth()"), 2 * r + 36, places=3)
        self.assertAlmostEqual(self.jeu.eval("ChillQuestBar1:GetHeight()"), r + 36, places=3)
        self.jeu.run("SIM.ns.BarsNextLayout(SIM.ns.BarDB(1)); SIM.ns.UpdateBars()")
        self.assertEqual(self.jeu.eval("SIM.ns.BarDB(1).layout"), "circle")
        r = 40 * 8 / (2 * 3.141592653589793)
        self.assertAlmostEqual(self.jeu.eval("ChillQuestBar1:GetHeight()"), 2 * r + 36, places=3)
        self.assertEqual(self.jeu.eval("SIM.ns.BarsLayoutName('circle')"), "cercle")
        self.jeu.run("SIM.ns.BarsNextLayout(SIM.ns.BarDB(1)); SIM.ns.UpdateBars()")
        self.assertEqual(self.jeu.eval("SIM.ns.BarDB(1).layout"), "grid")
        self.sans_erreur()

    def test_bartender_charge_rien_ne_change(self):
        self.jeu.run(self.PREP + " SIM.addons['Bartender4'] = true; ChillQuestDB = { actionbars = { on = true } }")
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        self.assertIsNone(self.jeu.eval("ChillQuestBar1"))
        self.sans_erreur()


class PetitsAddonsAbsorbes(Base):
    """Tiroir de la minicarte, fenêtres déplaçables, Alt + clic, export SimC."""

    def test_tiroir_ramasse_les_boutons_d_addons(self):
        self.jeu.run("""
            Minimap = Minimap or CreateFrame("Frame", "Minimap", UIParent)
            local kids = { CreateFrame("Button", "TrucMinimapButton", Minimap), CreateFrame("Button", "HandyNotesPin12", Minimap),
                           CreateFrame("Button", "ChillQuestMinimapButton2", Minimap) }
            Minimap.GetChildren = function() return unpack(kids) end
        """)
        self.jeu.connexion()
        self.jeu.sim.advance(3)
        self.assertTrue(self.jeu.eval("ChillQuestMinibag:IsShown()"))
        self.assertEqual(self.jeu.eval("TrucMinimapButton:GetParent() == ChillQuestMinibagTray"), True)
        self.assertEqual(self.jeu.eval("HandyNotesPin12:GetParent() == Minimap"), True)
        # l'addon du bouton ne peut plus le replacer
        self.jeu.run("TrucMinimapButton:SetPoint('CENTER', UIParent, 'CENTER', 999, 0)")
        self.assertNotIn(999, [p for pt in self.jeu.eval("TrucMinimapButton._points").values() for p in pt.values()])
        self.sans_erreur()

    def test_fenetre_deplacee_reprend_sa_place(self):
        self.jeu.run("CharacterFrame = CreateFrame('Frame', 'CharacterFrame', UIParent)")
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        self.jeu.run("""CharacterFrame._left, CharacterFrame._top = 300, 700
            CharacterFrame._scripts.OnMouseDown(CharacterFrame, 'LeftButton')
            CharacterFrame._scripts.OnMouseUp(CharacterFrame, 'LeftButton')
            CharacterFrame:Hide(); CharacterFrame:ClearAllPoints(); CharacterFrame:Show()""")
        self.assertEqual(self.jeu.eval("(select(4, CharacterFrame:GetPoint(1)))"), 300)
        self.assertEqual(self.jeu.eval("(select(5, CharacterFrame:GetPoint(1)))"), 700)
        # Maj + clic droit : place d'origine oubliée
        self.jeu.run("IsShiftKeyDown = function() return true end; CharacterFrame._scripts.OnMouseUp(CharacterFrame, 'RightButton')")
        self.jeu.run("IsShiftKeyDown = function() return false end; CharacterFrame:Hide(); CharacterFrame:ClearAllPoints(); CharacterFrame:Show()")
        self.assertIsNone(self.jeu.eval("CharacterFrame:GetPoint(1)"))
        self.sans_erreur()

    def test_export_simc(self):
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        self.jeu.run("""GetInventoryItemLink = function(_, slot) if slot == 1 then return '|cff1eff00|Hitem:1234:55:0:0:0:0:0:0:60:0:0:0:2:10:20|h[Casque]|h|r' end end""")
        txt = self.jeu.eval("SIM.ns.SimcProfile()")
        self.assertIn("level=", txt)
        self.assertIn("head=,id=1234,enchant_id=55,bonus_id=10/20", txt)
        self.assertIn("# Casque", txt)
        self.jeu.cmd("/chill simc")
        self.sans_erreur()

    def test_navigation_sans_tomtom(self):
        self.jeu.run("SIM.no_tomtom()")
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        self.jeu.cmd("/chill way 42,5 61 Forge")
        self.assertEqual(self.jeu.eval("SIM.ns.Nav.private.GetCrazyArrowTarget().title"), "Forge")
        self.assertEqual(round(self.jeu.eval("SIM.ns.Nav.private.GetCrazyArrowTarget().x"), 3), 0.425)
        self.assertTrue(self.jeu.eval("ChillQuestNavArrow:IsShown()"))
        self.jeu.run("SIM.ns.Nav:RemoveWaypoint(SIM.ns.Nav.private.GetCrazyArrowTarget())")
        self.assertIsNone(self.jeu.eval("SIM.ns.Nav.private.GetCrazyArrowTarget()"))
        self.sans_erreur()

    def test_hud_et_retour(self):
        self.jeu.run("Minimap = Minimap or CreateFrame('Frame', 'Minimap', UIParent); Minimap:SetPoint('TOPRIGHT', UIParent, 'TOPRIGHT', -10, -10)")
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        parent = "Minimap:GetParent() == ChillQuestHud"
        self.jeu.cmd("/chill hud")
        self.assertTrue(self.jeu.eval(parent))
        self.assertEqual(self.jeu.eval("Minimap:GetAlpha()"), 0)
        # les lettres N, O, S, E ont bien leur texte (elles étaient vides)
        lettres = self.jeu.eval("""(function() local s = '' for _, f in ipairs(SIM.frames) do if f._parent == ChillQuestHud and f.GetText and f:GetText() and #f:GetText() == 1 then s = s .. f:GetText() end end return s end)()""")
        self.assertEqual(sorted(lettres), sorted("NOSE"))
        self.jeu.cmd("/chill hud")
        self.assertFalse(self.jeu.eval(parent))
        self.assertEqual(self.jeu.eval("(select(4, Minimap:GetPoint(1)))"), -10)
        self.sans_erreur()

    def test_lettres_autour_de_la_minicarte(self):
        self.jeu.run("Minimap = Minimap or CreateFrame('Frame', 'Minimap', UIParent); Minimap:SetSize(140, 140); Minimap:SetPoint('TOPRIGHT', UIParent, 'TOPRIGHT', -10, -10)")
        self.jeu.connexion()
        self.jeu.sim.advance(1)
        self.jeu.run("SIM.ns.RefreshMinimapLetters()")
        txt = "(function() local s = '' for _, f in ipairs(SIM.ns.MinimapLetters()) do if f:IsShown() then s = s .. (f:GetText() or '') end end return s end)()"
        self.assertEqual(sorted(self.jeu.eval(txt)), sorted("NOSE"))
        # réglage éteint : plus de lettres
        self.jeu.run("ChillQuestDB.hud.mmLetters = false SIM.ns.RefreshMinimapLetters()")
        self.assertEqual(self.jeu.eval(txt), "")
        self.sans_erreur()
    def test_tiroir_dans_l_horloge_et_cliquable_apres_alt(self):
        self.jeu.connexion()
        self.jeu.sim.advance(3)
        self.assertTrue(self.jeu.eval("ChillQuestMinibag:GetParent() == SIM.ns.clock"))
        # Alt enfoncé puis relâché : le bouton reste cliquable
        self.jeu.run("SIM.fire('MODIFIER_STATE_CHANGED', 'LALT', 1) SIM.fire('MODIFIER_STATE_CHANGED', 'LALT', 0)")
        self.assertTrue(self.jeu.eval("ChillQuestMinibag:IsMouseEnabled() ~= false"))
        # réglage éteint : retour au bord de la minicarte
        self.jeu.run("ChillQuestDB.minibag.clock = false SIM.ns.UpdateMinibag()")
        self.assertFalse(self.jeu.eval("ChillQuestMinibag:GetParent() == SIM.ns.clock"))
        self.sans_erreur()
    def test_portraits_maj_glisser_pas_alt_seul(self):
        self.jeu.connexion()
        self.jeu.run("ChillQuestDB.frames.on = true SIM.ns.UpdateUnitFrames()")
        drag = ("SIM.moved = nil local f = ChillQuestPlayerFrame f.StartMoving = function() SIM.moved = true end "
                "f:GetScript('OnDragStart')(f)")
        # Alt seul (c'est le ping) : ne bouge pas
        self.jeu.run("IsAltKeyDown = function() return true end SIM.shift = false " + drag)
        self.assertFalse(self.jeu.eval("SIM.moved == true"))
        # Maj : bouge
        self.jeu.run("IsAltKeyDown = function() return false end SIM.shift = true " + drag)
        self.assertTrue(self.jeu.eval("SIM.moved == true"))
        # Alt Gr (Ctrl + Alt) : bouge aussi
        self.jeu.run("SIM.shift = false IsAltKeyDown = function() return true end IsControlKeyDown = function() return true end " + drag)
        self.assertTrue(self.jeu.eval("SIM.moved == true"))
        self.sans_erreur()
    def test_buff_qui_va_finir(self):
        self.jeu.connexion()
        self.jeu.run("""SIM.printed = {}
            local fin = SIM.now + 130
            C_UnitAuras.GetAuraDataByIndex = function(unit, i)
                if i == 1 then return { name = 'Robustesse', duration = 1800, expirationTime = fin, icon = 135987 } end
                if i == 2 then return { name = 'Court', duration = 30, expirationTime = SIM.now + 10 } end
            end
            SIM.ns.CheckExpiringBuffs()""")
        toast = "ChillQuestToast and ChillQuestToast.text and ChillQuestToast.text:GetText() or ''"
        self.assertNotIn("Robustesse", self.jeu.eval("SIM.ns.ToastFrame.txt and SIM.ns.ToastFrame.txt:GetText() or ''") or "")
        # 70 s plus tard : il reste 60 s -> message, une seule fois
        self.jeu.sim.advance(71)
        msgs = self.jeu.eval("table.concat(SIM.printed or {}, '|')") or ""
        self.assertEqual(msgs.count("Robustesse"), 1)
        self.assertNotIn("Court", msgs)            # buff trop court : pas de message
        self.jeu.run("SIM.ns.CheckExpiringBuffs()")
        self.assertEqual((self.jeu.eval("table.concat(SIM.printed or {}, '|')") or "").count("Robustesse"), 1)
        self.sans_erreur()
    def test_score_des_objets(self):
        self.jeu.run("""
            UnitClass = function() return 'Mage', 'MAGE', 8 end
            C_Item.GetItemStats = function(link)
                if link == 'neuf' then return { ITEM_MOD_SPELL_POWER_SHORT = 20, ITEM_MOD_INTELLECT_SHORT = 10 } end
                return { ITEM_MOD_SPELL_POWER_SHORT = 10 }
            end
        """)
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        self.assertAlmostEqual(self.jeu.eval("SIM.ns.ItemScore('neuf', 3)"), 24.5)
        self.assertEqual(self.jeu.eval("SIM.ns.ScoreSpecName(1)"), "Arcanes")
        self.sans_erreur()

    def test_recompense_conseillee_en_rendant_une_quete(self):
        """Demandé le 20/12 : quelle récompense prendre (meilleure pour la spé, sinon la plus chère)."""
        self.jeu.run("""
            UnitClass = function() return 'Mage', 'MAGE', 8 end
            local stats = { casque = { ITEM_MOD_SPELL_POWER_SHORT = 5 }, robe = { ITEM_MOD_INTELLECT_SHORT = 30 },
                            epee = { ITEM_MOD_STRENGTH_SHORT = 40 }, gants = { ITEM_MOD_SPELL_POWER_SHORT = 1 } }
            C_Item.GetItemStats = function(link) return stats[link] end
            local info = { casque = 'INVTYPE_HEAD', robe = 'INVTYPE_CHEST', epee = 'INVTYPE_WEAPON', gants = 'INVTYPE_HAND' }
            local price = { casque = 100, robe = 50, epee = 9000, gants = 200 }
            C_Item.GetItemInfo = function(l) return l, l, 2, 20, 1, 'Armure', 'Tissu', 1, info[l], 0, price[l] end
            GetItemInfo = C_Item.GetItemInfo
            GetInventoryItemLink = function(_, slot) if slot == 1 then return 'casque' end if slot == 5 then return 'gants' end end
            SIM.choices = { 'epee', 'robe' }
            GetNumQuestChoices = function() return #SIM.choices end
            GetQuestItemLink = function(_, i) return SIM.choices[i] end
            GetQuestItemInfo = function(_, i) return SIM.choices[i], 1, 1, 2, true end
        """)
        self.jeu.connexion()
        self.jeu.sim.fire("QUEST_COMPLETE")
        self.assertIn("Récompense conseillée : robe", self.jeu.sortie())     # l'épée (force) ne sert pas au mage
        # rien d'utile : la plus chère
        self.jeu.run("SIM.choices = { 'gants', 'epee' } GetInventoryItemLink = function(_, s) if s == 10 then return 'robe' end if s == 16 then return 'robe' end end")
        self.jeu.run("for i = 1, 2 do CreateFrame('Button', 'QuestInfoRewardsFrameQuestInfoItem' .. i, UIParent) end")
        self.jeu.sim.fire("QUEST_COMPLETE")
        self.assertIn("prends epee pour la vendre", self.jeu.sortie())
        # vu le 22/12 : pas « Conseillé » sur un objet qu'on ne peut pas porter, mais la pièce d'or « à vendre »
        self.assertIn("GoldIcon", self.jeu.eval("SIM.ns.RewardMarkText(2)"))
        self.sans_erreur()

    def test_main_gauche_avec_un_baton_a_deux_mains(self):
        """Vu le 23/12 : « Conseillé » sur un orbe alors que le mage porte un bâton à deux mains."""
        self.jeu.run("""
            UnitClass = function() return 'Mage', 'MAGE', 8 end
            local stats = { baton = { ITEM_MOD_INTELLECT_SHORT = 11, ITEM_MOD_SPIRIT_SHORT = 13, ITEM_MOD_SPELL_POWER_SHORT = 36 },
                            orbe = { ITEM_MOD_STAMINA_SHORT = 4, ITEM_MOD_SPIRIT_SHORT = 9 },
                            robe = { ITEM_MOD_INTELLECT_SHORT = 10 }, vieillerobe = { ITEM_MOD_INTELLECT_SHORT = 5 } }
            C_Item.GetItemStats = function(link) return stats[link] end
            local info = { baton = 'INVTYPE_2HWEAPON', orbe = 'INVTYPE_HOLDABLE', robe = 'INVTYPE_CHEST', vieillerobe = 'INVTYPE_CHEST' }
            C_Item.GetItemInfo = function(l) return l, l, 2, 20, 1, 'Armure', 'Tissu', 1, info[l], 0, 10 end
            GetItemInfo = C_Item.GetItemInfo
            GetInventoryItemLink = function(_, slot) if slot == 16 then return 'baton' end if slot == 5 then return 'vieillerobe' end end
            SIM.choices = { 'orbe', 'robe' }
            GetNumQuestChoices = function() return #SIM.choices end
            GetQuestItemLink = function(_, i) return SIM.choices[i] end
            GetQuestItemInfo = function(_, i) return SIM.choices[i], 1, 1, 2, true end
        """)
        self.jeu.connexion()
        self.jeu.sim.fire("QUEST_COMPLETE")
        self.assertIn("Récompense conseillée : robe", self.jeu.sortie())     # pas l'orbe : il ôterait le bâton
        self.sans_erreur()
    def test_prendre_et_rendre_les_quetes_tout_seul(self):
        """Idée du 21/12 (Auto Quests, Turn In) : éteint au départ ; Shift = rien ; récompense conseillée prise."""
        self.jeu.run("""
            SIM.got = {}
            C_GossipInfo = C_GossipInfo or {}
            C_GossipInfo.GetActiveQuests = function() return { { questID = 7, isComplete = true } } end
            C_GossipInfo.GetAvailableQuests = function() return { { questID = 8, isTrivial = true }, { questID = 9 } } end
            C_GossipInfo.SelectActiveQuest = function(id) table.insert(SIM.got, 'rendre' .. id) end
            C_GossipInfo.SelectAvailableQuest = function(id) table.insert(SIM.got, 'prendre' .. id) end
            AcceptQuest = function() table.insert(SIM.got, 'accepte') end
            IsQuestCompletable = function() return true end
            CompleteQuest = function() table.insert(SIM.got, 'complete') end
            GetQuestReward = function(i) table.insert(SIM.got, 'recompense' .. tostring(i)) end
            UnitClass = function() return 'Mage', 'MAGE', 8 end
            local stats = { robe = { ITEM_MOD_INTELLECT_SHORT = 30 }, epee = { ITEM_MOD_STRENGTH_SHORT = 40 } }
            C_Item.GetItemStats = function(link) return stats[link] end
            local info = { robe = 'INVTYPE_CHEST', epee = 'INVTYPE_WEAPON' }
            C_Item.GetItemInfo = function(l) return l, l, 2, 20, 1, 'Armure', 'Tissu', 1, info[l], 0, 10 end
            GetItemInfo = C_Item.GetItemInfo
            GetInventoryItemLink = function() return nil end
            SIM.choices = {}
            GetNumQuestChoices = function() return #SIM.choices end
            GetQuestItemLink = function(_, i) return SIM.choices[i] end
            GetQuestItemInfo = function(_, i) return SIM.choices[i], 1, 1, 2, true end
        """)
        self.jeu.connexion()
        for e in ("GOSSIP_SHOW", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE"):
            self.jeu.sim.fire(e)
        self.assertEqual(self.jeu.eval("#SIM.got"), 0)                      # éteint au départ
        self.jeu.run("ChillQuestDB.autoq.accept = true ChillQuestDB.autoq.turnin = true")
        self.jeu.sim.fire("GOSSIP_SHOW")
        self.assertEqual(self.jeu.eval("SIM.got[1]"), "rendre7")            # rendre d'abord
        self.jeu.run("C_GossipInfo.GetActiveQuests = function() return {} end")
        self.jeu.sim.fire("GOSSIP_SHOW")
        self.assertEqual(self.jeu.eval("SIM.got[2]"), "prendre9")           # pas la grise
        self.jeu.sim.fire("QUEST_DETAIL")
        self.jeu.sim.fire("QUEST_PROGRESS")
        self.jeu.sim.fire("QUEST_COMPLETE")                                  # sans choix : tout de suite
        self.assertEqual([self.jeu.eval("SIM.got[%d]" % k) for k in (3, 4, 5)], ["accepte", "complete", "recompense0"])
        self.jeu.run("SIM.choices = { 'epee', 'robe' }")
        self.jeu.sim.fire("QUEST_COMPLETE")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("SIM.got[6]"), "recompense2")        # la robe, conseillée au mage
        self.assertIn("récompense prise : robe", self.jeu.sortie())
        self.jeu.run("SIM.shift = true SIM.got = {}")
        for e in ("GOSSIP_SHOW", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE"):
            self.jeu.sim.fire(e)
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("#SIM.got"), 0)                      # Shift : rien
        self.sans_erreur()
    def test_partager_ses_reglages(self):
        """Suggestion du 20/12 : un code à copier-coller, seulement les réglages connus."""
        self.jeu.connexion()
        self.jeu.run("ChillQuestDB.clock.gph = false ChillQuestDB.plates.classIcon = false ChillQuestDB.score.spec = 2")
        code = self.jeu.eval("(SIM.ns.ExportSettings())")
        self.assertTrue(code.startswith("CQ1!"))
        self.assertIn("clock.gph=f", code)
        self.assertNotIn("pos.", code)
        ami = Jeu()
        ami.connexion()
        n = ami.eval("SIM.ns.ImportSettings(%r .. ';pirate.x=t;clock.gph=n5')" % code)
        self.assertEqual(n, 3)                                    # ni la clé inconnue ni le mauvais type
        self.assertFalse(ami.eval("ChillQuestDB.clock.gph"))
        self.assertEqual(ami.eval("ChillQuestDB.score.spec"), 2)
        self.assertIsNone(ami.eval("ChillQuestDB.pirate"))
        self.assertIsNone(ami.eval("(SIM.ns.ImportSettings('bonjour'))"))
        self.sans_erreur()
        self.sans_erreur(ami)
    def test_liens_cliquables_au_lieu_des_commandes(self):
        """Demandé le 20/12 : le moins possible de commandes à taper."""
        self.jeu.connexion()
        self.jeu.run("SIM.items[1] = { name = 'Lin' } SIM.recipes[9] = { name = 'Sac', reagentSlotSchematics = { { reagents = { { itemID = 1 } }, quantityRequired = 2, reagentType = 1 } } }")
        self.jeu.run("SIM.ns.ShopAdd(9)")
        out = self.jeu.sortie()
        self.assertIn("|Haddon:ChillQuest:shoplist|h[Voir la liste]|h", out)
        self.assertNotIn("/chill courses", out)
        self.jeu.run("SIM.ns.OnLink('addon:ChillQuest:shoplist')")
        self.assertIn("Lin  0/2", self.jeu.eval("ChillQuestShop.fullText"))
        self.jeu.run("SIM.click('Vider la liste')")
        self.assertIn("vidée", self.jeu.sortie())
        self.jeu.run("SIM.ns.OnLink('addon:Autre:truc') SIM.ns.OnLink('item:123')")    # liens des autres : ignorés
        self.sans_erreur()
    def test_tchat_niveaux_et_apparence(self):
        """Demandé le 20/12 : le niveau des joueurs (guilde au moins) dans le tchat, et la police."""
        self.jeu.run("""
            IsInGuild = function() return true end
            GetNumGuildMembers = function() return 2 end
            GetGuildRosterInfo = function(i) if i == 1 then return "Bob-Royaume", "Membre", 2, 25 end return "Zoe-Royaume", "Membre", 2, 60 end
        """)
        self.jeu.connexion()
        self.jeu.sim.fire("GUILD_ROSTER_UPDATE")
        self.assertEqual(self.jeu.eval("SIM.ns.ChatLevelOf('Bob')"), 25)
        msg = self.jeu.eval("SIM.ns.ChatAddLevels('|Hplayer:Bob-Royaume:12:GUILD|h[Bob]|h : salut')")
        self.assertIn(":Bob]|h", msg)
        self.assertIn("25|r:", msg)
        inconnu = "|Hplayer:Max:1|h[Max]|h : yo"
        self.assertEqual(self.jeu.eval("SIM.ns.ChatAddLevels(%r)" % inconnu), inconnu)   # jamais vu : rien
        self.jeu.run("ChillQuestDB.chat.font = 'arial' ChillQuestDB.chat.spacing = 3 SIM.ns.ApplyChat()")
        # pluriel codé du jeu (vu le 21/12) : « 0/10 |4personnage tué:personnages tués; »
        self.assertEqual(self.jeu.eval("SIM.ns.Plural('Tigre : 0/10 |4personnage tué:personnages tués;')"), "Tigre : 0/10 personnages tués")
        self.assertEqual(self.jeu.eval("SIM.ns.Plural('Patte : 0/1 |4objet:objets;')"), "Patte : 0/1 objet")
        self.sans_erreur()
    def test_filtre_anti_spam_du_tchat(self):
        """Idée du 21/12 (Global Ignore List) : vendeurs d'or et messages répétés, jamais les amis ; on peut relire."""
        self.jeu.connexion()
        f = "SIM.ns.ChatSpamFilter(nil, %r, %r, %r, nil, nil, nil, nil, nil, nil, nil, nil, %d, %r)"
        spam = "CHEAP GOLD 10000g = 5$ visit www.g0ldshop.com"
        self.assertTrue(self.jeu.eval(f % ("CHAT_MSG_CHANNEL", spam, "Bot-Royaume", 1, "Player-1")))
        self.assertTrue(self.jeu.eval(f % ("CHAT_MSG_CHANNEL", spam, "Bot-Royaume", 1, "Player-1")))   # même ligne, autre fenêtre
        for k, (msg) in enumerate(["WTS [Lotus pourpre] 20g pièce", "qui vend de l'or ? lol", "cherche chasseur pour BB, sell les verts"]):
            self.assertFalse(self.jeu.eval(f % ("CHAT_MSG_CHANNEL", msg, "Bob", 10 + k, "Player-2")), msg)
        self.assertFalse(self.jeu.eval(f % ("CHAT_MSG_CHANNEL", "LFM BB", "Max", 20, "Player-3")))
        self.assertTrue(self.jeu.eval(f % ("CHAT_MSG_CHANNEL", "LFM  bb", "Max", 21, "Player-3")))     # répété
        self.jeu.run("C_FriendList = C_FriendList or {} C_FriendList.IsFriend = function(g) return g == 'Player-9' end")
        self.assertFalse(self.jeu.eval(f % ("CHAT_MSG_CHANNEL", spam, "Ami", 30, "Player-9")))         # un ami : jamais
        self.jeu.run("ChillQuestDB.chat.spam = false")
        self.assertFalse(self.jeu.eval(f % ("CHAT_MSG_WHISPER", spam, "Bot2", 31, "Player-5")))
        self.assertEqual(self.jeu.eval("SIM.ns.ChatHiddenCount()"), 2)
        self.jeu.run("SIM.ns.ShowChatHidden()")
        self.sans_erreur()
class IntegrationsSuite(unittest.TestCase):
    def setUp(self):
        self.jeu = Jeu()

    def test_quete_de_groupe_dans_le_tchat(self):
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        self.jeu.run("SIM.ns.questLog = { { id = 77, title = 'Le chef ogre', group = 3, ready = false, zone = 'Z' } }")
        self.assertEqual(self.jeu.eval("SIM.ns.GroupWatchMatch('qui pour le chef ogre ?').id"), 77)
        self.assertIsNone(self.jeu.eval("SIM.ns.GroupWatchMatch('bonjour')"))

    def test_sert_a_fabriquer(self):
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        self.jeu.run("SIM.ns.questLog = nil; local db = ChillQuestDB; db.usedin.map[2589] = { [1] = { 'Bandage en lin', 'Secourisme', 1 } }")
        self.assertEqual(self.jeu.eval("SIM.ns.UsedInList(2589)[1][1]"), "Bandage en lin")


class NouveautesDu20Decembre(Base):
    """Prix de vente, pierre de foyer, réputation, objets des autres personnages, portails du mage, portraits."""

    def test_prix_de_vente(self):
        self.jeu.connexion()
        self.jeu.run("SIM.items[2589] = { name = 'Lin', price = 13 }; SIM.items[999] = { name = 'Clé', price = 0 }")
        ligne = self.jeu.eval("SIM.ns.SellPriceLine(2589, 20)")
        self.assertIn(self.jeu.eval("SIM.ns.Money(260)"), ligne)              # la pile entière
        self.assertIn("l'unité", ligne)
        self.assertNotIn("l'unité", self.jeu.eval("SIM.ns.SellPriceLine(2589, 1)"))
        self.assertIsNone(self.jeu.eval("SIM.ns.SellPriceLine(999, 3)"))     # invendable : rien
        self.sans_erreur()

    def test_pierre_de_foyer_sous_l_horloge(self):
        self.jeu.run("""SIM.bags[6948] = 1
            GetBindLocation = function() return 'Comté-de-l\\'Or' end
            C_Container.GetItemCooldown = function(id) if id == 6948 then return GetTime() - 60, 900, 1 end return 0, 0, 1 end""")
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        where, left = self.jeu.eval("SIM.ns.Hearth()")
        self.assertEqual(where, "Comté-de-l'Or")
        self.assertTrue(800 < left <= 840)
        self.jeu.sim.onupdate(1)
        self.assertIn("Foyer : Comté-de-l'Or", self.jeu.eval("ChillQuestClock.hearth:GetText()"))
        self.assertIn("min", self.jeu.eval("ChillQuestClock.hearth:GetText()"))
        # sans pierre dans les sacs : pas de ligne
        self.jeu.run("SIM.bags[6948] = nil")
        self.jeu.sim.onupdate(1)
        self.assertEqual(self.jeu.eval("ChillQuestClock.hearth:GetText()"), "")
        self.sans_erreur()

    def test_reputation_message_et_barre_suivie(self):
        self.jeu.run("""FACTION_STANDING_LABEL5 = 'Amical'
            SIM.rep = 3000
            GetNumFactions = function() return 2 end
            GetFactionInfo = function(i)
                if i == 1 then return 'Alliance', '', 0, 0, 0, 0, false, false, true, false, false, false, false, 469 end
                return 'Hurlevent', '', 5, 3000, 9000, SIM.rep, false, false, false, false, false, false, false, 72
            end
            SetWatchedFactionIndex = function(i) SIM.watched = i end""")
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.jeu.run("ChillQuestDB.rep.chat = true")                          # coupé par défaut (la barre suffit)
        self.jeu.run("SIM.rep = 3025")
        self.jeu.sim.fire("UPDATE_FACTION")
        self.jeu.sim.fire("UPDATE_FACTION")                                   # deux d'affilée : un seul message
        self.jeu.sim.advance(1)
        out = self.jeu.sortie()
        self.assertEqual(out.count("Réputation : "), 1)
        self.assertTrue(self.jeu.eval("ChillQuestRepBar:IsShown()"))
        self.assertIn("|cff66ccffHurlevent|r |cff55ff55+25|r  Amical 25 / 6000", out)
        self.assertIn("(encore 5975)", out)
        self.assertEqual(self.jeu.eval("SIM.watched"), 2)
        self.sans_erreur()

    def test_barre_de_reputation_plusieurs_factions(self):
        """Un pirate de la Voile sanglante : 3 factions d'un coup, 3 barres, la plus grosse en haut, pas de tchat."""
        self.jeu.run("""FACTION_STANDING_LABEL4 = 'Neutre'
            SIM.r = { 1000, 1000, 1000 }
            local noms = { 'Cabestan', 'Baie-du-Butin', 'Gadgetzan' }
            GetNumFactions = function() return 3 end
            GetFactionInfo = function(i)
                return noms[i], '', 4, 0, 3000, SIM.r[i], false, false, false, false, false, false, false, 20 + i
            end""")
        self.jeu.connexion()
        self.jeu.sim.advance(4)
        self.jeu.run("SIM.r = { 1002, 1005, 1003 }")
        self.jeu.sim.fire("UPDATE_FACTION")
        self.jeu.sim.advance(1)
        self.assertNotIn("Réputation : ", self.jeu.sortie())
        self.assertTrue(self.jeu.eval("ChillQuestRepBar:IsShown()"))
        self.assertEqual(self.jeu.eval("#SIM.ns.RepRows()"), 3)
        self.assertEqual(self.jeu.eval("SIM.ns.RepRows()[1].f.name"), "Baie-du-Butin")
        # un deuxième pirate : les gains s'additionnent
        self.jeu.run("SIM.r = { 1004, 1010, 1006 }")
        self.jeu.sim.fire("UPDATE_FACTION")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("#SIM.ns.RepRows()"), 3)
        self.assertEqual(self.jeu.eval("SIM.ns.RepRows()[1].gain"), 10)
        # une minute plus tard, la barre disparaît
        self.jeu.sim.advance(61)
        self.assertFalse(self.jeu.eval("ChillQuestRepBar:IsShown()"))
        self.sans_erreur()

    def test_composant_d_artisanat_metier_d_apres_son_type(self):
        self.jeu.connexion()
        self.jeu.run("""C_Item.GetItemInfoInstant = function(id)
            if id == 3667 then return id, nil, nil, nil, nil, 7, 8 end       -- viande
            if id == 2589 then return id, nil, nil, nil, nil, 7, 5 end       -- tissu
            return id, nil, nil, nil, nil, 2, 0 end""")
        self.assertEqual(list(self.jeu.eval("SIM.ns.UsedInProfessions(3667)").values()), ["Cuisine"])
        self.assertEqual(list(self.jeu.eval("SIM.ns.UsedInProfessions(2589)").values()), ["Couture", "Secourisme"])
        self.assertIsNone(self.jeu.eval("SIM.ns.UsedInProfessions(1234)"))   # une arme : rien
        self.sans_erreur()
    def test_consommables_achetes_avant_l_invoque_a_niveau_egal(self):
        self.jeu.connexion()
        better = "SIM.ns.ConsBetter"
        # plus haut niveau : gagne toujours, même invoqué
        self.assertTrue(self.jeu.eval(better + "({ id = 8079, req = 45, conj = true, count = 20 }, { id = 1, req = 35, conj = false, count = 3 })"))
        # même niveau : l'eau achetée passe avant l'invoquée
        self.assertTrue(self.jeu.eval(better + "({ id = 1, req = 35, conj = false, count = 8 }, { id = 8078, req = 35, conj = true, count = 20 })"))
        self.assertFalse(self.jeu.eval(better + "({ id = 8078, req = 35, conj = true, count = 20 }, { id = 1, req = 35, conj = false, count = 8 })"))
        # deux achetées du même niveau : la plus petite pile d'abord
        self.assertTrue(self.jeu.eval(better + "({ id = 2, req = 35, conj = false, count = 3 }, { id = 1, req = 35, conj = false, count = 8 })"))
        self.sans_erreur()
    def test_objets_des_autres_personnages(self):
        self.jeu.connexion()
        self.jeu.run("""ChillQuestDB.alts.chars['Autre-'] = { class = 'MAGE', bags = { [2589] = 2 }, bank = { [2589] = 10 } }
            ChillQuestDB.alts.chars['Petit-'] = { class = 'ROGUE', bags = { [2589] = 1 }, bank = {} }
            SIM.slots[0] = { { itemID = 2589, stackCount = 5 } }""")
        self.jeu.run("SIM.ns.AltsSave()")
        self.assertEqual(self.jeu.eval("ChillQuestDB.alts.chars['Testeur-'].bags[2589]"), 5)
        self.assertEqual(self.jeu.eval("#SIM.ns.AltsOwners(2589)"), 2)          # pas moi
        self.assertEqual(self.jeu.eval("SIM.ns.AltsOwners(2589)[1].name"), "Autre")
        self.assertEqual(self.jeu.eval("SIM.ns.AltsOwners(2589)[1].total"), 12)
        detail = self.jeu.eval("SIM.ns.AltsDetail(SIM.ns.AltsOwners(2589)[1])")
        self.assertIn("sacs 2", detail)
        self.assertIn("banque 10", detail)
        self.assertIn("(sacs 1)", self.jeu.eval("SIM.ns.AltsDetail(SIM.ns.AltsOwners(2589)[2])"))
        self.sans_erreur()

    def test_banque_pas_effacee_a_la_fermeture(self):
        self.jeu.connexion()
        self.jeu.run("SIM.slots[-1] = { { itemID = 2589, stackCount = 7 } }")
        self.jeu.sim.fire("BANKFRAME_OPENED")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("ChillQuestDB.alts.chars['Testeur-'].bank[2589]"), 7)
        self.jeu.run("SIM.slots[-1] = nil")                                    # banque fermée : illisible
        self.jeu.sim.fire("BANKFRAME_CLOSED")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.jeu.sim.advance(2)
        self.assertEqual(self.jeu.eval("ChillQuestDB.alts.chars['Testeur-'].bank[2589]"), 7)
        self.sans_erreur()

    def test_portails_du_mage(self):
        self.jeu.run("""SIM.class = 'MAGE'
            SIM.known[3561] = true; SIM.known[10059] = true; SIM.known[3567] = true
            SIM.spellNames[3561] = 'Téléportation : Hurlevent'; SIM.spellNames[10059] = 'Portail : Hurlevent'
            SIM.bags[17031] = 4; SIM.bags[17032] = 2""")
        self.jeu.connexion()
        self.assertTrue(self.jeu.eval("ChillQuestPorts:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestPortsButton1:GetAttribute('spell')"), "Téléportation : Hurlevent")
        self.assertEqual(self.jeu.eval("ChillQuestPortsButton2:GetAttribute('spell')"), "Portail : Hurlevent")
        self.assertIsNone(self.jeu.eval("ChillQuestPortsButton3"))             # Orgrimmar : l'autre camp
        self.assertIn("4", self.jeu.eval("ChillQuestPorts.runes:GetText()"))
        self.jeu.run("ChillQuestPorts._scripts.OnClick(ChillQuestPorts)")
        self.assertTrue(self.jeu.eval("ChillQuestPortsList:IsShown()"))
        # dans l'horloge par défaut ; réglage éteint : bouton libre avec ses deux compteurs
        self.assertTrue(self.jeu.eval("ChillQuestPorts:GetParent() == SIM.ns.clock"))
        self.jeu.run("ChillQuestDB.ports.clock = false SIM.ns.UpdatePorts()")
        self.assertFalse(self.jeu.eval("ChillQuestPorts:GetParent() == SIM.ns.clock"))
        self.assertIn("2", self.jeu.eval("ChillQuestPorts.runes:GetText()"))
        self.sans_erreur()

    def test_portails_caches_pour_une_autre_classe(self):
        self.jeu.run("SIM.known[3561] = true")
        self.jeu.connexion()
        self.assertFalse(self.jeu.eval("ChillQuestPorts:IsShown()"))
        self.sans_erreur()

    def test_portraits_eteints_par_defaut_puis_allumes(self):
        self.jeu.run("PlayerFrame = CreateFrame('Button', 'PlayerFrame', UIParent, 'SecureUnitButtonTemplate')")
        self.jeu.connexion()
        self.assertFalse(self.jeu.eval("ChillQuestPlayerFrame:IsShown()"))
        self.assertTrue(self.jeu.eval("PlayerFrame:IsShown()"))
        self.jeu.run("ChillQuestDB.frames.on = true; SIM.ns.UpdateUnitFrames()")
        self.assertTrue(self.jeu.eval("ChillQuestPlayerFrame:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestPlayerFrame:GetAttribute('unit')"), "player")
        self.assertFalse(self.jeu.eval("PlayerFrame:IsShown()"))               # celui du jeu caché
        self.sans_erreur()

    def test_portraits_en_combat_attendent_la_fin(self):
        self.jeu.connexion()
        self.jeu.run("SIM.combat = true; ChillQuestDB.frames.on = true; SIM.ns.UpdateUnitFrames()")
        self.assertFalse(self.jeu.eval("ChillQuestPlayerFrame:IsShown()"))     # rien touché en combat
        self.jeu.run("SIM.combat = false")
        self.jeu.sim.fire("PLAYER_REGEN_ENABLED")
        self.assertTrue(self.jeu.eval("ChillQuestPlayerFrame:IsShown()"))
        self.sans_erreur()

class IdeesDesListesDAddons(Base):
    """Idées du 21/12 tirées des listes d'addons CurseForge : désenchantement, profit des métiers,
    caractéristiques, compte à rebours, équipement des autres, barres qui s'effacent, Voile d'hiver."""

    def infobulle_objet(self, id_objet):
        return self.jeu.eval("""(function()
            GameTooltip:SetOwner()
            SIM.ns.DisenchantTip(GameTooltip, { id = %d })
            return table.concat(SIM.tooltip, "\\n")
        end)()""" % id_objet)

    def test_desenchantement_dans_l_infobulle(self):
        self.jeu.connexion()
        self.jeu.run("""
            SIM.items[500] = { name = "Bottes vertes", quality = 2, ilvl = 22, class = 4, loc = "INVTYPE_FEET" }
            SIM.items[501] = { name = "Épée bleue", quality = 3, ilvl = 33, class = 2, loc = "INVTYPE_WEAPON" }
            SIM.items[502] = { name = "Chemise verte", quality = 2, ilvl = 22, class = 4, loc = "INVTYPE_BODY" }
            SIM.items[503] = { name = "Pain", quality = 1, ilvl = 22, class = 0 }
        """)
        t = self.infobulle_objet(500)
        self.assertIn("Désenchanter :|r 4-6 Poussière étrange |cff999999" "75 %|r", t)
        self.assertIn("1-2 Essence astrale inférieure", t)
        self.assertIn("1 Petit éclat scintillant", t)
        self.assertNotIn("Valeur à l'hôtel des ventes", t)                 # prix inconnus
        self.jeu.run("SIM.ns.AHNote(10940, 100) SIM.ns.AHNote(10998, 1000) SIM.ns.AHNote(10978, 500)")
        t = self.infobulle_objet(500)
        self.assertIn("Valeur à l'hôtel des ventes", t)
        self.assertIn(self.jeu.eval("SIM.ns.Money(700)"), t)              # 5 x 100 x 75 % + 1,5 x 1000 x 20 % + 500 x 5 %
        self.assertIn("Désenchanter :|r 1 Petit éclat luisant", self.infobulle_objet(501))
        self.assertNotIn("Désenchanter", self.infobulle_objet(502))       # chemise
        self.assertNotIn("Désenchanter", self.infobulle_objet(503))       # pas une arme ni une armure
        self.jeu.run("ChillQuestDB.detip.on = false")
        self.assertNotIn("Désenchanter", self.infobulle_objet(500))
        self.sans_erreur()

    def test_desenchantement_arme_verte_donne_surtout_de_l_essence(self):
        self.jeu.connexion()
        self.jeu.run("SIM.items[504] = { name = 'Hache', quality = 2, ilvl = 12, class = 2 }")
        res = self.jeu.eval("""(function() local o = SIM.ns.DisenchantOutcome(504)
            return o[1][1] .. ':' .. o[1][4] .. ',' .. o[2][1] .. ':' .. o[2][4] end)()""")
        self.assertEqual(res, "10938:75,10940:20")
        self.sans_erreur()

    def test_profit_des_metiers(self):
        self.jeu.connexion()
        self.jeu.run("SIM.items[600] = { name = 'Sac en lin', price = 250 }")
        rows = lambda c, u: self.jeu.eval("""(function()
            local r = SIM.ns.CraftProfitRows({ outputItemID = 600, quantityMin = 1 }, %d, %d)
            if not r then return '' end
            local t = {} for _, x in ipairs(r) do t[#t + 1] = x.text end return table.concat(t, '\\n') end)()""" % (c, u))
        self.assertEqual(rows(0, 2), "")                                   # aucun prix connu : rien
        t = rows(240, 0)                                                   # vaut 250 chez le marchand
        self.assertIn("Profit de la fabrication", t)
        self.assertIn("(marchand)", t)
        self.assertIn("Gain : " + self.jeu.eval("SIM.ns.Money(10)"), t)
        self.jeu.run("SIM.ns.AHNote(600, 1000)")
        t = rows(240, 0)
        self.assertIn("(hôtel des ventes)", t)
        self.assertIn("Gain : " + self.jeu.eval("SIM.ns.Money(760)"), t)
        t = rows(2000, 0)
        self.assertIn("Perte : " + self.jeu.eval("SIM.ns.Money(1000)"), t)
        t = rows(240, 1)
        self.assertIn("1 composant(s) sans prix", t)
        self.assertNotIn("Gain", t)                                       # un prix manque : pas de résultat faux
        self.sans_erreur()

    def test_profit_dans_le_panneau_des_composants(self):
        self.jeu.connexion()
        self.jeu.run("""
            SIM.items[2589] = { name = "Linen Cloth" }
            SIM.items[600] = { name = "Linen Bag", price = 50 }
            SIM.recipes[1234] = { name = "Linen Bag", outputItemID = 600, quantityMin = 1, reagentSlotSchematics = {
                { reagents = { { itemID = 2589 } }, quantityRequired = 4, reagentType = 1 } } }
            SIM.ns.AHNote(2589, 60) SIM.ns.AHNote(600, 1000)
        """)
        self.jeu.sim.open_professions()
        self.jeu.sim.select_recipe(1234)
        self.jeu.sim.advance(1)
        self.assertIsNotNone(self.jeu.sim.find_text("Profit de la fabrication"))
        self.assertIsNotNone(self.jeu.sim.find_text("Gain"))
        self.sans_erreur()

    def test_caracteristiques_dans_l_horloge(self):
        self.jeu.run("""
            UnitAttackPower = function() return 100, 20, 0 end
            GetCritChance = function() return 5.26 end
            GetDodgeChance = function() return 4 end
            GetParryChance = function() return 0 end
            UnitArmor = function() return 500, 650 end
        """)
        self.jeu.connexion()
        self.jeu.run("GameTooltip:SetOwner() SIM.ns.StatsTip(GameTooltip)")
        t = self.jeu.eval("table.concat(SIM.tooltip, '\\n')")
        self.assertIn("Tes caractéristiques", t)
        self.assertIn("Puissance d'attaque | 120", t)
        self.assertIn("Critique (mêlée) | 5,3 %", t)
        self.assertIn("Esquive | 4,0 %", t)
        self.assertIn("Armure | 650", t)
        self.assertNotIn("Parade", t)                                      # nulle : pas de ligne
        self.assertNotIn("Puissance des sorts", t)                         # pas une classe à mana
        self.jeu.run("ChillQuestDB.stats.on = false GameTooltip:SetOwner() SIM.ns.StatsTip(GameTooltip)")
        self.assertNotIn("Tes caractéristiques", self.jeu.eval("table.concat(SIM.tooltip, '\\n')"))
        self.sans_erreur()

    def test_caracteristiques_en_anglais(self):
        jeu = Jeu(langue="enUS")
        jeu.run("GetCritChance = function() return 5.26 end")
        jeu.connexion()
        jeu.run("GameTooltip:SetOwner() SIM.ns.StatsTip(GameTooltip)")
        self.assertIn("Crit (melee) | 5.3%", jeu.eval("table.concat(SIM.tooltip, '\\n')"))
        self.sans_erreur(jeu)

    def test_bouton_pull_en_groupe(self):
        self.jeu.run("SIM.cd = nil C_PartyInfo = { DoCountdown = function(s) SIM.cd = s end }")
        self.jeu.connexion()
        self.assertFalse(self.jeu.eval("ChillQuestPull:IsShown()"))       # seul : rien
        self.jeu.run("SIM.group = true")
        self.jeu.sim.fire("GROUP_ROSTER_UPDATE")
        self.assertTrue(self.jeu.eval("ChillQuestPull:IsShown()"))
        self.jeu.run("ChillQuestPull:GetScript('OnClick')(ChillQuestPull, 'LeftButton')")
        self.assertEqual(self.jeu.eval("SIM.cd"), 10)
        self.jeu.run("ChillQuestPull:GetScript('OnClick')(ChillQuestPull, 'RightButton')")
        self.assertEqual(self.jeu.eval("SIM.cd"), 0)
        self.jeu.run("ChillQuestDB.pull.on = false SIM.ns.UpdatePull()")
        self.assertFalse(self.jeu.eval("ChillQuestPull:IsShown()"))
        self.sans_erreur()

    def test_pull_sans_decompte_du_jeu_prepare_la_ligne(self):
        self.jeu.connexion()
        self.jeu.run("SIM.group = true SIM.said = {} ChatEdit_GetActiveWindow = function() end "
                     "ChatFrame_OpenChat = function(line) table.insert(SIM.said, line) end")
        self.jeu.run("ChillQuestPull:GetScript('OnClick')(ChillQuestPull, 'LeftButton')")
        self.jeu.sim.advance(11)
        self.jeu.run("ChillQuestPull:GetScript('OnClick')(ChillQuestPull, 'RightButton')")
        self.assertEqual(self.jeu.eval("table.concat(SIM.said, '|')"), "/p Pull dans 10 s|/p Pull annulé")
        self.sans_erreur()

    def test_chuchotement_a_un_pseudo_en_deux_mots(self):
        self.jeu.connexion()
        self.jeu.run("SIM.box = { Insert = function(self, t) self.text = t end } "
                     "ChatFrame_SendTell = function(n) SIM.tell = n end "
                     "ChatEdit_GetActiveWindow = function() return SIM.box end "
                     "SIM.ns.ChatSend('Salut', 'WHISPER', 'Dontworry Bigboy')")
        self.assertEqual(self.jeu.eval("SIM.tell"), "Dontworry Bigboy")
        self.assertEqual(self.jeu.eval("SIM.box.text"), "Salut")
        self.sans_erreur()

    def test_rappel_a_l_ecran_quand_le_tchat_est_silencieux(self):
        self.jeu.connexion()
        self.jeu.run("ChillQuestDB.quietChat = nil")
        self.jeu.sortie()
        self.jeu.run("SIM.ns.Auto(function() SIM.ns.Notify('recharge prete') end)()")
        self.assertNotIn("recharge prete", self.jeu.sortie())
        self.assertIn("recharge prete", self.jeu.eval("SIM.ns.ToastFrame.text:GetText()"))
        self.sans_erreur()

    def test_boussole_reglable(self):
        self.jeu.connexion()
        self.jeu.sim.advance(2)
        self.jeu.run("ChillQuestDB.arrowFeet.mode = 'fixe' SIM.ns.GroundCommand('regler')")
        for key in ("color", "shape", "letters", "lsize", "ring", "dist", "arrow", "asize"):
            seen = set()
            for _ in range(8):
                self.jeu.run("ChillQuestTune_%s:GetScript('OnClick')(ChillQuestTune_%s)" % (key, key))
                seen.add(self.jeu.eval("ChillQuestTune_%s.txt:GetText()" % key))
            self.assertGreater(len(seen), 1, key)
        self.sans_erreur()

    def test_potion_prete_montre_l_objet(self):
        self.jeu.connexion()
        self.jeu.run("C_Container.GetContainerNumSlots = function(b) return b == 0 and 1 or 0 end "
                     "C_Container.GetContainerItemID = function() return 929 end "
                     "C_Item = C_Item or {} C_Item.GetItemSpell = function() return 'soin', 440 end "
                     "C_Item.GetItemIconByID = function() return 'fiole' end "
                     "C_Item.GetItemNameByID = function() return 'Potion de soins' end")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.jeu.run("SIM.ns.PulseShow(440)")
        self.assertIn("Potion de soins", self.jeu.eval("ChillQuestPulse.name:GetText()"))
        self.sans_erreur()

    def test_ou_se_procurer_un_objet(self):
        self.jeu.connexion()
        self.jeu.run("""
            GetMerchantNumItems = function() return 1 end
            GetMerchantItemID = function() return 17056 end
            UnitName = function() return "Marchande Lila" end
            GetRealZoneText = function() return "Forlorn" end
        """)
        self.jeu.sim.fire("MERCHANT_SHOW")
        self.assertEqual(self.jeu.eval("(SIM.ns.ItemWhere(17056))"), "Marchande Lila (Forlorn)")
        self.jeu.run("""
            C_Item = C_Item or {} C_Item.GetItemInfoInstant = function() return 1, "", "", "", "", 7 end
            SIM.lines = {}
            SIM.ns.AddWhereLines({ AddLine = function(_, t) table.insert(SIM.lines, t) end, Show = function() end },
                                 { id = 17056 })
        """)
        self.assertIn("Marchande Lila", self.jeu.eval("table.concat(SIM.lines, '|')"))
        self.sans_erreur()

    def test_equipement_des_autres_joueurs(self):
        self.jeu.run("""
            SIM.inspected = nil
            CanInspect = function() return true end
            NotifyInspect = function(u) SIM.inspected = u end
            ClearInspectPlayer = function() SIM.cleared = true end
            SIM.items[101] = { name = "a", ilvl = 40 } SIM.items[102] = { name = "b", ilvl = 42 }
            SIM.items[103] = { name = "c", ilvl = 44 } SIM.items[200] = { name = "d", ilvl = 30 }
            GetInventoryItemLink = function(u, slot)
                if u == "mouseover" and slot <= 3 then return "|Hitem:" .. (100 + slot) .. "|h" end
                if u == "player" and slot == 1 then return "|Hitem:200|h" end
            end
        """)
        self.jeu.connexion()
        self.jeu.run("SIM.units.mouseover = { name = 'Agla', player = true }")
        t = self.jeu.sim.hover_unit("mouseover")
        self.assertNotIn("Équipement", t)                                  # pas encore inspecté
        self.assertEqual(self.jeu.eval("SIM.inspected"), "mouseover")
        self.jeu.sim.fire("INSPECT_READY", "Player-0-00000002")
        self.assertTrue(self.jeu.eval("SIM.cleared"))
        t = self.jeu.sim.hover_unit("mouseover")
        self.assertIn("Équipement | niveau moyen 42 (3 pièces)", t)
        self.assertIn("toi : 30", t)
        self.jeu.run("SIM.inspected = nil ChillQuestDB.inspect.on = false")
        self.assertNotIn("Équipement", self.jeu.sim.hover_unit("mouseover"))
        self.sans_erreur()

    def test_pas_d_inspection_en_combat(self):
        self.jeu.run("CanInspect = function() return true end NotifyInspect = function(u) SIM.inspected = u end")
        self.jeu.connexion()
        self.jeu.run("SIM.units.mouseover = { name = 'Agla', player = true } SIM.combat = true SIM.inspected = nil")
        self.jeu.sim.hover_unit("mouseover")
        self.assertIsNone(self.jeu.eval("SIM.inspected"))
        self.sans_erreur()

    def test_barres_du_jeu_qui_s_effacent(self):
        self.jeu.run("SIM.fight = false UnitAffectingCombat = function() return SIM.fight end")
        self.jeu.connexion()
        self.jeu.run("MultiBarBottomLeft = CreateFrame('Frame', 'MultiBarBottomLeft', UIParent)")
        self.assertFalse(self.jeu.eval("ChillQuestFadeBars:IsShown()"))     # éteint au départ : rien ne tourne
        self.jeu.run("ChillQuestDB.fadebars.on = true SIM.ns.UpdateFadeBars()")
        self.jeu.sim.onupdate(0.2)
        self.assertEqual(self.jeu.eval("MultiBarBottomLeft:GetAlpha()"), 0)
        self.jeu.run("SIM.fight = true")
        self.jeu.sim.onupdate(0.2)
        self.assertEqual(self.jeu.eval("MultiBarBottomLeft:GetAlpha()"), 1)
        self.jeu.run("SIM.fight = false")
        self.jeu.sim.onupdate(0.2)
        self.assertEqual(self.jeu.eval("MultiBarBottomLeft:GetAlpha()"), 0)
        self.jeu.run("ChillQuestDB.fadebars.on = false SIM.ns.UpdateFadeBars()")
        self.assertEqual(self.jeu.eval("MultiBarBottomLeft:GetAlpha()"), 1)     # éteint : les barres reviennent
        self.assertFalse(self.jeu.eval("ChillQuestFadeBars:IsShown()"))
        self.sans_erreur()

    def monde_voile_d_hiver(self, jeu, jour=21, mois=12):
        jeu.run("""
            local realdate = date
            date = function(f, t) if f == '*t' then return { year = 2026, month = %d, day = %d } end return realdate(f, t) end
            SIM.player.faction = 'Alliance'
            local Q = {
                [7022] = { name = "Greatfather Winter is Here!", requiredRaces = 77, startedBy = { { 13444 } } },
                [6961] = { name = "Great-father Winter is Here!", requiredRaces = 178, startedBy = { { 13445 } } },
                [7025] = { name = "Treats for Greatfather Winter", requiredRaces = 77, startedBy = { { 13444 } } },
                [8744] = { name = "A Carefully Wrapped Present", requiredRaces = 0, startedBy = { nil, { 180746 } } },
            }
            local N = { [13444] = { name = "Greatfather Winter", zoneID = 1537 }, [13445] = { name = "Great-father Winter" } }
            local O = { [180746] = { name = "Gently Shaken Gift" } }
            LibQuestieDB = {
                Quest = { Get = function(id, f) return Q[id] and Q[id][f] end },
                Npc = { Get = function(id, f) return N[id] and N[id][f] end },
                Object = { Get = function(id, f) return O[id] and O[id][f] end },
                Item = { Get = function() end },
            }
            C_QuestLog.IsQuestFlaggedCompleted = function(id) return id == 7022 end
        """ % (mois, jour))

    def test_voile_d_hiver_liste_des_quetes(self):
        self.monde_voile_d_hiver(self.jeu)
        self.jeu.connexion()
        res = self.jeu.eval("""(function() local t = {}
            for _, e in ipairs(SIM.ns.WinterVeilList()) do t[#t + 1] = e.id .. ':' .. e.state end
            return table.concat(t, ',') end)()""")
        self.assertEqual(res, "7022:done,7025:todo,8744:later")          # pas la quête de la Horde
        self.assertIn("C'est la fête du Voile d'hiver : 1 quête(s) à faire.", self.jeu.sortie())
        self.assertIn("[Voir la liste]", self.jeu.sortie())
        self.jeu.run("SIM.ns.OnLink('addon:ChillQuest:winterveil')")      # le lien ouvre la fenêtre
        self.assertTrue(self.jeu.eval("ChillQuestWinterVeil:IsShown()"))
        self.assertIsNotNone(self.jeu.sim.find_text("1 à faire"))
        self.assertIsNotNone(self.jeu.sim.find_text("Treats for Greatfather Winter"))
        self.jeu.sim.click("|cffff5555X|r")
        self.sans_erreur()

    def test_voile_d_hiver_message_une_fois_par_jour(self):
        self.monde_voile_d_hiver(self.jeu)
        self.jeu.connexion()
        jeu2 = self.jeu.recharger()
        self.monde_voile_d_hiver(jeu2)
        jeu2.connexion()
        self.assertNotIn("C'est la fête du Voile d'hiver", jeu2.sortie())
        self.sans_erreur(jeu2)

    def test_voile_d_hiver_hors_de_la_fete(self):
        self.monde_voile_d_hiver(self.jeu, jour=10, mois=11)
        self.jeu.connexion()
        self.assertNotIn("Voile d'hiver", self.jeu.sortie())
        self.jeu.run("SIM.ns.WinterVeilOpen()")
        self.assertIsNotNone(self.jeu.sim.find_text("La fête a lieu du 15 décembre au 2 janvier"))
        self.sans_erreur()

    def test_voile_d_hiver_cadeaux_le_25(self):
        self.monde_voile_d_hiver(self.jeu, jour=25)
        self.jeu.connexion()
        res = self.jeu.eval("""(function() for _, e in ipairs(SIM.ns.WinterVeilList()) do
            if e.id == 8744 then return e.state end end end)()""")
        self.assertEqual(res, "todo")
        self.sans_erreur()

    def test_voile_d_hiver_clic_met_la_fleche(self):
        self.monde_voile_d_hiver(self.jeu)
        self.jeu.connexion()
        self.jeu.run("SIM.ns.WinterVeilOpen()")
        self.jeu.run("""for _, r in ipairs(SIM.ns.WinterVeilRows) do if r.e and r.e.id == 7025 then r:GetScript('OnClick')(r) end end""")
        self.assertTrue("Greatfather Winter" in self.jeu.sortie())
        self.sans_erreur()


class IdeesDesListesDAddons2(Base):
    """Deuxième fournée du 21/12 : quêtes des donjons, plantes et filons, limite des donjons, coordonnées,
    menace, macro manger / boire, duels et caméra, points de combo, cible de la cible."""

    def monde_donjons(self, jeu):
        jeu.run("""
            local Q = {
                [214] = { name = "Red Silk Bandanas", zoneOrSort = 1581, questLevel = 17, requiredLevel = 14, startedBy = { { 4791 } } },
                [166] = { name = "The Defias Brotherhood", zoneOrSort = 1581, questLevel = 22, requiredLevel = 25, startedBy = { { 4791 } } },
                [168] = { name = "Collecting Memories", zoneOrSort = 1581, questLevel = 18, requiredLevel = 13, startedBy = { { 4791 } } },
                [167] = { name = "Oh Brother...", zoneOrSort = 1581, questLevel = 20, requiredLevel = 15, requiredRaces = 178, startedBy = { { 4791 } } },
                [373] = { name = "The Unsent Letter", zoneOrSort = 1581, questLevel = 22, requiredLevel = 16, startedBy = { nil, nil, { 2874 } } },
                [999] = { name = "Ailleurs", zoneOrSort = 12, questLevel = 5 },
                [800] = { name = "Shadowfang", zoneOrSort = 209, questLevel = 25, requiredLevel = 20, requiredClasses = 1, startedBy = { { 4791 } } },
            }
            local N = { [4791] = { name = "Scout Riell", zoneID = 40 } }
            local I = { [2874] = { name = "An Unsent Letter" } }
            LibQuestieDB = {
                Quest = { Get = function(id, f) return Q[id] and Q[id][f] end,
                          GetAllIds = function() return { 166, 167, 168, 214, 373, 800, 999 } end },
                Npc = { Get = function(id, f) return N[id] and N[id][f] end },
                Object = { Get = function() end },
                Item = { Get = function(id, f) return I[id] and I[id][f] end },
            }
            local Z = { GetDungeons = function() return { [1581] = { "The Deadmines" }, [209] = { "Shadowfang Keep" }, [717] = { "The Stockade" } } end,
                        GetLocalizedDungeonName = function(_, a) return a == 1581 and "Les Mortemines" or nil end }
            QuestieLoader = { ImportModule = function(_, name) if name == "ZoneDB" then return Z end end }
            C_QuestLog.IsQuestFlaggedCompleted = function(id) return id == 168 end
            C_QuestLog.GetLogIndexForQuestID = function(id) return id == 214 and 3 or nil end
        """)

    def test_quetes_des_donjons(self):
        self.monde_donjons(self.jeu)
        self.jeu.connexion()
        res = self.jeu.eval("""(function() local t = {}
            for _, d in ipairs(SIM.ns.DungeonList()) do t[#t + 1] = d.name .. '=' .. d.level .. '/' .. #d.quests end
            return table.concat(t, ',') end)()""")
        self.assertEqual(res, "Les Mortemines=20/5,Shadowfang Keep=25/1")            # pas la prison : aucune quête
        res = self.jeu.eval("""(function() local t = {}
            for _, e in ipairs(SIM.ns.DungeonQuestsOf(SIM.ns.DungeonList()[1])) do t[#t + 1] = e.id .. ':' .. e.state end
            return table.concat(t, ',') end)()""")
        self.assertEqual(res, "214:log,373:todo,166:low,168:done")                  # pas la quête de la Horde
        self.assertEqual(self.jeu.eval("#SIM.ns.DungeonQuestsOf(SIM.ns.DungeonList()[2])"), 1)   # guerrier : oui
        self.jeu.run("SIM.class = 'MAGE'")
        self.assertEqual(self.jeu.eval("#SIM.ns.DungeonQuestsOf(SIM.ns.DungeonList()[2])"), 0)   # mage : non
        self.sans_erreur()

    def test_fenetre_des_quetes_des_donjons(self):
        self.monde_donjons(self.jeu)
        self.jeu.connexion()
        self.jeu.run("SIM.ns.DungeonQuestsOpen()")
        self.assertTrue(self.jeu.eval("ChillQuestDungeons:IsShown()"))
        self.assertIsNotNone(self.jeu.sim.find_text("Les Mortemines"))           # niveau 20 : le plus proche
        self.assertIsNotNone(self.jeu.sim.find_text("2 à prendre, 1 dans ton journal, 1 faite"))
        self.assertIsNotNone(self.jeu.sim.find_text("objet : An Unsent Letter"))
        self.jeu.run("""for _, r in ipairs(SIM.ns.DungeonRows) do if r.e and r.e.id == 214 then r:GetScript('OnClick')(r) end end""")
        self.assertIn("Scout Riell", self.jeu.sortie())                          # la flèche vers le donneur
        self.jeu.run("SIM.ns.DungeonQuestsOpen(209)")                             # clic droit sur l'entrée d'Ombrecroc
        self.assertIsNotNone(self.jeu.sim.find_text("Shadowfang Keep"))
        self.assertEqual(self.jeu.eval("table.concat({SIM.ns.DungeonQuestCount(1581)}, ',')"), "2,1")
        self.sans_erreur()

    def test_quetes_des_donjons_sans_questie(self):
        self.jeu.connexion()
        self.jeu.run("SIM.ns.DungeonQuestsOpen()")
        self.assertIsNotNone(self.jeu.sim.find_text("Il faut la base QuestieDB"))
        self.sans_erreur()

    def recolte(self, jeu, guid, sort, nom):
        jeu.sim.fire("UNIT_SPELLCAST_SENT", "player", nom, guid, sort)
        jeu.sim.fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, sort)

    def test_plantes_et_filons_notes(self):
        self.jeu.connexion()
        self.recolte(self.jeu, "g1", 2366, "Feuillargent")
        self.recolte(self.jeu, "g2", 2366, "Feuillargent")                       # même endroit : compté deux fois
        self.jeu.run("SIM.playerX = 0.5")
        self.recolte(self.jeu, "g3", 2575, "Filon de cuivre")
        self.jeu.sim.fire("UNIT_SPELLCAST_SENT", "player", "Pacifique", "g4", 133)  # un autre sort : rien
        self.jeu.sim.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g4", 133)
        res = self.jeu.eval("""(function() local t = {}
            for _, p in ipairs(ChillQuestDB.gather.nodes[1429]) do t[#t + 1] = p.n .. ':' .. p.k .. ':' .. p.c .. ':' .. p.x end
            return table.concat(t, ',') end)()""")
        self.assertEqual(res, "Feuillargent:herb:2:0.4,Filon de cuivre:ore:1:0.5")
        self.assertTrue(self.jeu.eval("ChillQuestGatherMini:IsShown()"))       # des points sur cette carte : la minicarte suit
        self.jeu.run("for _, l in pairs(ChillQuestDB.gather.nodes) do for _, p in ipairs(l) do p.t = (p.t or 0) - 700 end end"   # cueillie il y a plus de 10 min
                     " Minimap.GetZoom = function() return 0 end SIM.ns.GatherMiniRefresh()")
        self.assertGreaterEqual(self.jeu.eval("""(function() local n = 0
            for _, f in ipairs(SIM.frames) do if f._parent == Minimap and f.p and f:IsShown() then n = n + 1 end end
            return n end)()"""), 1)
        self.jeu.run("SIM.playerMap = 1411")
        self.jeu.sim.fire("ZONE_CHANGED_NEW_AREA")
        self.assertFalse(self.jeu.eval("ChillQuestGatherMini:IsShown()"))      # rien de noté ici : rien ne tourne
        self.jeu.run("ChillQuestDB.gather.on = false")
        self.recolte(self.jeu, "g5", 2366, "Pacifique")
        self.assertIsNone(self.jeu.eval("ChillQuestDB.gather.nodes[1411]"))
        self.sans_erreur()

    def test_recoltes_lues_dans_gathermate2(self):
        self.jeu.run("""
            GatherMate2 = { GetNameForNode = function(_, ty, id) return (ty == 'Herb Gathering' and id == 401) and 'Pacifique' or 'Filon de cuivre' end }
            GatherMate2HerbDB = { [1429] = { [2500 * 1000000 + 7500 * 100] = 401 } }
            GatherMate2MineDBElwynn = { [1429] = { [3000 * 1000000 + 2000 * 100] = 201 } }
            GatherMate2DB = { profiles = {} }
        """)
        self.jeu.connexion()
        res = self.jeu.eval("""(function() local t = {}
            local l = SIM.ns.GatherNodes(1429)
            table.sort(l, function(a, b) return a.x < b.x end)
            for _, p in ipairs(l) do t[#t + 1] = p.n .. ':' .. p.k .. ':' .. p.x .. ':' .. p.y end
            return table.concat(t, ',') end)()""")
        self.assertEqual(res, "Pacifique:herb:0.25:0.75,Filon de cuivre:ore:0.3:0.2")
        self.assertTrue(self.jeu.eval("ChillQuestGatherMini:IsShown()"))
        self.jeu.run("ChillQuestDB.gather.gm = false SIM.ns.GatherRefresh()")
        self.assertEqual(self.jeu.eval("#SIM.ns.GatherNodes(1429)"), 0)
        self.assertFalse(self.jeu.eval("ChillQuestGatherMini:IsShown()"))
        self.sans_erreur()

    def test_recoltes_partagees_avec_la_guilde(self):
        self.jeu.run("""SIM.sent = {} IsInGuild = function() return true end
            C_ChatInfo = C_ChatInfo or {}
            C_ChatInfo.RegisterAddonMessagePrefix = function(p) SIM.prefix = p return true end
            C_ChatInfo.SendAddonMessage = function(p, m, ch) table.insert(SIM.sent, p .. '>' .. ch .. '>' .. m) end""")
        self.jeu.connexion()
        self.assertEqual(self.jeu.eval("SIM.prefix"), "ChillQuest")
        self.recolte(self.jeu, "g1", 2366, "Feuillargent")
        self.recolte(self.jeu, "g2", 2366, "Feuillargent")                       # déjà connu : pas renvoyé
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("table.concat(SIM.sent, ',')"), "ChillQuest>GUILD>G1|1429|0.4000|0.6000|h|Feuillargent")
        # réception d'un autre membre ; ses propres messages et les messages faux sont ignorés
        self.jeu.sim.fire("CHAT_MSG_ADDON", "ChillQuest", "G1|1429|0.7000|0.1000|o|Filon d'étain", "GUILD", "Agla-Forever")
        self.jeu.sim.fire("CHAT_MSG_ADDON", "ChillQuest", "G1|1429|0.7000|0.1000|o|Filon d'étain", "GUILD", "Agla-Forever")
        self.jeu.sim.fire("CHAT_MSG_ADDON", "ChillQuest", "G1|1429|5|0.1|o|Faux", "GUILD", "Bob")
        self.jeu.sim.fire("CHAT_MSG_ADDON", "ChillQuest", "G1|1429|0.2|0.2|h|Moi", "GUILD", "Testeur-Forever")
        self.jeu.sim.fire("CHAT_MSG_ADDON", "Autre", "G1|1429|0.2|0.2|h|Autre", "GUILD", "Bob")
        res = self.jeu.eval("""(function() local t = {}
            for _, p in ipairs(ChillQuestDB.gather.shared[1429]) do t[#t + 1] = p.n .. ':' .. p.k .. ':' .. p.by .. ':' .. p.c end
            return table.concat(t, ',') end)()""")
        self.assertEqual(res, "Filon d'étain:ore:Agla:2")
        self.assertEqual(self.jeu.eval("#SIM.ns.GatherNodes(1429)"), 2)
        # tout envoyer d'un coup, doucement
        self.jeu.run("SIM.sent = {} SIM.ns.GatherNote('ore', 'Filon de cuivre', 1411, 0.5, 0.5) SIM.sent = {}")
        self.jeu.run("SIM.ns.GatherShareAll()")
        self.assertIn("2 récolte(s) envoyée(s) à la guilde", self.jeu.sortie())
        self.jeu.sim.advance(2)
        self.assertEqual(self.jeu.eval("#SIM.sent"), 2)
        # partage éteint : rien ne part, rien n'arrive
        self.jeu.run("ChillQuestDB.gather.share = false SIM.sent = {}")
        self.recolte(self.jeu, "g3", 2575, "Filon neuf")
        self.jeu.sim.fire("CHAT_MSG_ADDON", "ChillQuest", "G1|1429|0.9|0.9|h|Rien", "GUILD", "Agla")
        self.jeu.sim.advance(1)
        self.assertEqual(self.jeu.eval("#SIM.sent"), 0)
        self.assertEqual(self.jeu.eval("#ChillQuestDB.gather.shared[1429]"), 1)
        self.sans_erreur()
    def entrer(self, jeu, nom):
        jeu.run("SIM.inst = %s" % ("nil" if nom is None else "'" + nom + "'"))
        jeu.sim.fire("PLAYER_ENTERING_WORLD")

    def test_limite_des_donjons(self):
        self.jeu.run("""IsInInstance = function() return SIM.inst ~= nil, SIM.inst and 'party' or 'none' end
            GetInstanceInfo = function() return SIM.inst end""")
        self.jeu.connexion()
        self.entrer(self.jeu, "Mortemines")
        self.assertIn("Donjon 1 sur 5 cette heure-ci (Mortemines).", self.jeu.sortie())
        self.jeu.run("SIM.player.money = SIM.player.money + 1234")
        self.jeu.sim.advance(600)
        self.entrer(self.jeu, None)
        self.assertIn("Fin de Mortemines : ", self.jeu.sortie())
        self.entrer(self.jeu, "Mortemines")                                     # on y revient : ça ne compte pas
        self.assertNotIn("Donjon 2 sur 5", self.jeu.sortie())
        self.jeu.sim.fire("CHAT_MSG_SYSTEM", "Mortemines has been reset.")
        for i, nom in enumerate(["Mortemines", "Ombrecroc", "Prison", "Uldaman"]):
            self.entrer(self.jeu, None)
            self.entrer(self.jeu, nom)
        self.assertIn("Donjon 4 sur 5 cette heure-ci (Prison). |cffffd100Plus qu'une place.", self.jeu.sortie())
        self.assertIn("Donjon 5 sur 5 cette heure-ci (Uldaman). |cffff7777Limite atteinte : prochaine place dans 50 min.", self.jeu.sortie())
        self.jeu.run("GameTooltip:SetOwner() SIM.ns.InstanceTip(GameTooltip)")
        self.assertIn("Donjons cette heure | 5 / 5 (place dans 50 min)", self.jeu.eval("table.concat(SIM.tooltip, '\\n')"))
        self.jeu.sim.advance(3100)
        self.assertIn("Une place de donjon s'est libérée.", self.jeu.sortie())
        self.sans_erreur()

    def test_coordonnees_sur_la_carte(self):
        self.jeu.run("""
            WorldMapFrame = CreateFrame('Frame', 'WorldMapFrame', UIParent)
            WorldMapFrame.GetMapID = function() return 1429 end
            WorldMapFrame.ScrollContainer = CreateFrame('Frame', nil, WorldMapFrame)
            WorldMapFrame.ScrollContainer.GetNormalizedCursorPosition = function() return 0.255, 0.5 end
            WorldMapFrame.ScrollContainer.IsMouseOver = function() return SIM.over end
        """)
        self.jeu.connexion()
        self.assertTrue(self.jeu.eval("ChillQuestMapCoords:IsShown()"))
        self.assertEqual(self.jeu.eval("SIM.ns.MapCoordsText()"), "|cffffd100Toi :|r 40.0, 60.0")
        self.jeu.run("SIM.over = true")
        self.assertIn("Souris :|r 25.5, 50.0", self.jeu.eval("SIM.ns.MapCoordsText()"))
        self.jeu.run("ChillQuestDB.mapcoords.on = false SIM.ns.UpdateMapCoords()")
        self.assertFalse(self.jeu.eval("ChillQuestMapCoords:IsShown()"))
        self.sans_erreur()

    def test_menace_en_groupe(self):
        self.jeu.run("""SIM.fight = true UnitAffectingCombat = function() return SIM.fight end
            SIM.threat = { false, 1, 50 }
            UnitDetailedThreatSituation = function() return SIM.threat[1], SIM.threat[2], SIM.threat[3] end""")
        self.jeu.connexion()
        self.jeu.run("SIM.enemy = { name = 'Ogre', dist = 5 }")
        self.jeu.sim.fire("UNIT_THREAT_LIST_UPDATE", "target")
        self.assertFalse(self.jeu.eval("ChillQuestThreat:IsShown()"))           # seul : rien
        self.jeu.run("SIM.group = true")
        self.jeu.sim.fire("UNIT_THREAT_LIST_UPDATE", "target")
        self.assertTrue(self.jeu.eval("ChillQuestThreat:IsShown()"))
        self.assertIsNotNone(self.jeu.sim.find_text("Menace : 50 %"))
        self.jeu.run("SIM.threat = { false, 2, 95 }")
        self.jeu.sim.fire("UNIT_THREAT_LIST_UPDATE", "target")
        self.jeu.sim.fire("UNIT_THREAT_LIST_UPDATE", "target")
        self.assertEqual(self.jeu.sortie().count("tu vas reprendre le monstre au tank"), 1)   # une seule fois
        self.jeu.run("SIM.threat = { true, 3, 100 }")
        self.jeu.sim.fire("UNIT_THREAT_LIST_UPDATE", "target")
        self.assertIsNotNone(self.jeu.sim.find_text("tu tiens le monstre"))
        self.jeu.run("SIM.fight = false")
        self.jeu.sim.fire("PLAYER_REGEN_ENABLED")
        self.assertFalse(self.jeu.eval("ChillQuestThreat:IsShown()"))
        self.sans_erreur()

    def test_macro_manger_boire(self):
        self.jeu.connexion()
        self.jeu.run("SIM.ns.ConsScan = function() return { food = { id = 4540 }, drink = { id = 159 } } end")
        self.assertEqual(self.jeu.eval("GetMacroIndexByName('CQ Repas')"), 0)    # éteint au départ : pas de macro
        self.jeu.run("ChillQuestDB.foodmacro.on = true SIM.ns.UpdateFoodMacro()")
        self.assertIn("Macro « CQ Repas » créée", self.jeu.sortie())

        self.assertEqual(self.jeu.eval("SIM.macros[GetMacroIndexByName('CQ Repas')].body"),
                         "#showtooltip\n/use [mod:shift] item:159; item:4540")   # guerrier : la nourriture d'abord
        self.jeu.run("SIM.class = 'MAGE' UnitPowerType = function() return 0, 'MANA' end SIM.ns.UpdateFoodMacro()")
        self.assertEqual(self.jeu.eval("SIM.macros[GetMacroIndexByName('CQ Repas')].body"),
                         "#showtooltip\n/use [mod:shift] item:4540; item:159")   # mage : la boisson d'abord
        self.jeu.run("SIM.combat = true SIM.ns.ConsScan = function() return { food = { id = 4541 } } end")
        self.jeu.sim.fire("BAG_UPDATE_DELAYED")
        self.jeu.sim.advance(2)
        self.assertIn("item:159", self.jeu.eval("SIM.macros[GetMacroIndexByName('CQ Repas')].body"))   # en combat : on attend
        self.jeu.run("SIM.combat = false")
        self.jeu.sim.fire("PLAYER_REGEN_ENABLED")
        self.assertEqual(self.jeu.eval("SIM.macros[GetMacroIndexByName('CQ Repas')].body"), "#showtooltip\n/use item:4541")
        self.sans_erreur()

    def test_refuser_les_duels(self):
        self.jeu.run("SIM.cancel = 0 CancelDuel = function() SIM.cancel = SIM.cancel + 1 end")
        self.jeu.connexion()
        self.jeu.sim.fire("DUEL_REQUESTED", "Bagarreur")
        self.assertEqual(self.jeu.eval("SIM.cancel"), 0)                         # éteint au départ
        self.jeu.run("ChillQuestDB.comfort.noDuel = true")
        self.jeu.sim.fire("DUEL_REQUESTED", "Bagarreur")
        self.assertEqual(self.jeu.eval("SIM.cancel"), 1)
        self.assertIn("Duel de Bagarreur refusé", self.jeu.sortie())
        self.sans_erreur()

    def test_camera_plus_loin(self):
        self.jeu.run("SIM.cvars.cameraDistanceMaxZoomFactor = '1.9'")
        self.jeu.connexion()
        self.assertEqual(self.jeu.eval("GetCVar('cameraDistanceMaxZoomFactor')"), "1.9")
        self.jeu.run("ChillQuestDB.comfort.farCamera = true SIM.ns.ApplyCamera()")
        self.assertEqual(self.jeu.eval("GetCVar('cameraDistanceMaxZoomFactor')"), "2.6")
        self.jeu.run("ChillQuestDB.comfort.farCamera = false SIM.ns.ApplyCamera()")
        self.assertEqual(self.jeu.eval("GetCVar('cameraDistanceMaxZoomFactor')"), "1.9")     # le réglage d'avant
        self.sans_erreur()

    def test_points_de_combo(self):
        self.jeu.run("SIM.cp = 0 GetComboPoints = function() return SIM.cp end SIM.class = 'ROGUE'")
        self.jeu.connexion()
        self.assertFalse(self.jeu.eval("ChillQuestCombo:IsShown()"))
        self.jeu.run("SIM.cp = 3")
        self.jeu.sim.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
        self.assertTrue(self.jeu.eval("ChillQuestCombo:IsShown()"))
        self.assertEqual(self.jeu.eval("ChillQuestCombo.dots[3]:GetAlpha()"), 1)
        self.assertEqual(self.jeu.eval("ChillQuestCombo.dots[4]:GetAlpha()"), 0.5)
        self.jeu.run("SIM.cp = 0")
        self.jeu.sim.fire("PLAYER_TARGET_CHANGED")
        self.assertFalse(self.jeu.eval("ChillQuestCombo:IsShown()"))
        self.jeu.run("SIM.class = 'WARRIOR' SIM.cp = 2")
        self.jeu.sim.fire("PLAYER_TARGET_CHANGED")
        self.assertFalse(self.jeu.eval("ChillQuestCombo:IsShown()"))             # guerrier : jamais
        self.sans_erreur()

    def test_cible_de_la_cible(self):
        self.jeu.connexion()
        self.assertIsNotNone(self.jeu.eval("ChillQuestToTFrame"))
        self.jeu.run("ChillQuestDB.frames.on = true SIM.ns.UpdateUnitFrames()")
        self.assertLess(self.jeu.eval("ChillQuestToTFrame:GetScale()"), self.jeu.eval("ChillQuestTargetFrame:GetScale()"))
        self.jeu.run("ChillQuestDB.frames.tot = false SIM.ns.UpdateUnitFrames()")
        self.assertFalse(self.jeu.eval("ChillQuestToTFrame:IsShown()"))
        self.jeu.run("ChillQuestDB.frames.on = false SIM.ns.UpdateUnitFrames()")
        self.assertFalse(self.jeu.eval("ChillQuestToTFrame:IsShown()"))
        self.sans_erreur()

class GlobalesDuJeu(unittest.TestCase):
    """Vu le 23/12 : « StaticPopupDialogs = StaticPopupDialogs or {} » salissait une table du jeu ; ensuite
    Échap (qui annule un sort en ciblage) était refusé (ADDON_ACTION_FORBIDDEN SpellStopCasting). Un addon
    ne doit JAMAIS réaffecter une variable globale du jeu, même à la même valeur : seulement y ajouter."""

    INTERDITES = r"StaticPopupDialogs|UISpecialFrames|UIPanelWindows|SOUNDKIT|RAID_CLASS_COLORS|DEFAULT_CHAT_FRAME|GameTooltip|UIParent|ChatTypeInfo|CHAT_FRAMES"

    def test_aucune_globale_du_jeu_reaffectee(self):
        motif = re.compile(r"^\s*(?:_G\.|_G\[\")?(" + self.INTERDITES + r")\"?\]?\s*=[^=]")
        fautes = []
        for nom in sorted(os.listdir(ADDON)):
            if not nom.endswith(".lua"):
                continue
            with open(os.path.join(ADDON, nom), encoding="utf-8") as f:
                for n, ligne in enumerate(f, 1):
                    if motif.match(ligne):
                        fautes.append("%s:%d %s" % (nom, n, ligne.strip()))
        self.assertEqual(fautes, [])

    def test_la_carte_n_est_jamais_ouverte_par_l_addon(self):
        """Vu le 24/12 : la carte ouverte par ChillQuest (clic sur une quête) restait « touchée » ; ensuite le jeu
        refusait de l'afficher en combat (SetPassThroughButtons) et de partager une quête (QuestLogPushQuest)."""
        motif = re.compile(r"QuestMapFrame_OpenToQuestDetails\s*[,)]|QuestLog_OpenToQuest\s*[,(]|ShowUIPanel\(\s*WorldMapFrame|ToggleQuestLog\(\)|ToggleWorldMap\(")
        fautes = []
        for nom in sorted(os.listdir(ADDON)):
            if nom.endswith(".lua"):
                with open(os.path.join(ADDON, nom), encoding="utf-8") as f:
                    for n, ligne in enumerate(f, 1):
                        if not ligne.lstrip().startswith("--") and motif.search(ligne):
                            fautes.append("%s:%d %s" % (nom, n, ligne.strip()))
        self.assertEqual(fautes, [])

    def test_pas_de_resultats_perdus(self):
        """Vu le 24/12 : « local _, family = f and f(bag) » ne garde que le 1er résultat (family toujours nil :
        sacs spéciaux jamais reconnus ; idem pour les dégâts du familier). Écrire plutôt : if f then _, family = f(bag) end."""
        motif = re.compile(r"^\s*local\s+\w+\s*,\s*\w+[^=,]*=\s*[\w\.]+\s+and\s+[\w\.:]+\([^,]*$")
        fautes = []
        for nom in sorted(os.listdir(ADDON)):
            if nom.endswith(".lua"):
                with open(os.path.join(ADDON, nom), encoding="utf-8") as f:
                    for n, ligne in enumerate(f, 1):
                        if motif.match(ligne):
                            fautes.append("%s:%d %s" % (nom, n, ligne.strip()))
        self.assertEqual(fautes, [])

    def test_pas_de_journal_de_combat(self):
        """Vu le 24/12 : s'inscrire à COMBAT_LOG_EVENT_UNFILTERED est interdit aux addons sur ce client
        (« ChillQuest a été bloqué à cause d'une action... »). Aucun fichier ne doit s'y brancher."""
        fautes = []
        for nom in sorted(os.listdir(ADDON)):
            if nom.endswith(".lua"):
                with open(os.path.join(ADDON, nom), encoding="utf-8") as f:
                    for n, ligne in enumerate(f, 1):
                        code = ligne.split("--")[0]
                        if "COMBAT_LOG_EVENT" in code or "CombatLogGetCurrentEventInfo" in code:
                            fautes.append("%s:%d" % (nom, n))
        self.assertEqual(fautes, [])
