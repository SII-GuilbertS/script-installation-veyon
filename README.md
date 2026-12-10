# Scripts d'installation Veyon pour le collège

Scripts Windows (`.bat`) pour installer [Veyon](https://veyon.io), un logiciel libre et gratuit qui permet de superviser les ordinateurs des élèves. Avec Veyon, on peut voir les écrans, les verrouiller, présenter son écran, allumer ou éteindre les postes, etc.

> **Source** : ces scripts sont adaptés du kit publié par **Julien Delmas** dans l'article
> [« Veyon, l'application libre et gratuite de supervision des ordinateurs des élèves »](https://blog.juliendelmas.fr/?veyon-l-application-libre-et-gratuite-de-supervision-des-ordinateurs-des-eleves)
> (blog.juliendelmas.fr, mai 2022). Merci à lui.
>
> **Ajouts par rapport au kit d'origine** : nom des postes dans Veyon donné automatiquement (`SALLE-PC01`, `SALLE-PC02`…), import automatique des postes sur le poste prof, vérification des droits administrateur, attente de la fin de l'installation, journal par poste, écran vert ou rouge selon le résultat.

Une documentation complète, prête à imprimer, se trouve dans [`Documentation_Veyon.pdf`](Documentation_Veyon.pdf).

---

## Contenu

| Fichier | Rôle |
|---|---|
| `install_veyon_eleves.bat` | Installe Veyon **sans** la console Master et copie la **clé publique**. Nomme le poste dans Veyon. |
| `maj_cles_eleves.bat` | Poste élève **déjà installé** : met à jour uniquement la clé publique (supprime les anciennes, redémarre le service). Sans réinstallation. |
| `install_veyon_profs.bat` | Installe Veyon **avec** la console Master. **À la première installation, crée la paire de clés** et la range sur la clé USB ; ensuite, réutilise ces mêmes clés sur chaque poste prof. |
| `importer_postes_veyon.bat` | À lancer sur le poste prof : importe d'un coup dans Veyon tous les `postes*.csv` du dossier et de ses sous-dossiers. |
| `veyon-setup.exe` | Programme d'installation de Veyon (64 bits). |
| `config/config.json` | Configuration appliquée à l'installation : authentification par clés. |
| `config/cles_eleves/` | Clé **publique**, pour les postes élèves. Remplie automatiquement par `install_veyon_profs.bat`. |
| `config/cles_profs/` | Clé publique et clé **privée**, pour les postes profs. Remplie automatiquement par `install_veyon_profs.bat`. **Les clés ne sont pas dans ce dépôt.** |

Fichiers créés pendant l'utilisation, eux aussi absents du dépôt : `postes.csv` (la liste des postes) et `logs\NOM-DU-PC.log` (un journal par poste).

---

## Les clés : à lire avant tout

Veyon utilise une **paire de clés** :

- **La clé privée** reste sur les postes profs. C'est elle qui donne le droit de **voir et de contrôler** les postes élèves.
- **La clé publique** est copiée sur chaque poste élève. Elle permet au poste élève de vérifier que celui qui se connecte possède bien la clé privée qui va avec. On peut la diffuser sans risque.

> ⚠️ **Qui possède la clé privée peut voir et contrôler tous les postes élèves**, depuis n'importe quel PC branché sur le réseau du collège.

### Règles de sécurité

1. **Utilisez votre propre paire de clés.** Elle est créée automatiquement à la première installation d'un poste prof. Les clés du kit d'origine de Julien Delmas sont celles de son auteur, et toutes les personnes qui ont téléchargé le kit ont la même : ne les utilisez pas.
2. **Ne publiez jamais la clé privée.** Les dossiers de clés sont exclus de ce dépôt par `.gitignore`. Ne la mettez ni sur GitHub, ni dans un ENT, ni dans un mail.
3. **Rangez la clé USB d'installation** des postes profs dans un endroit sûr, ou utilisez une clé USB réservée aux postes profs.
4. **Ne lancez jamais `install_veyon_profs.bat` sur un poste élève.**
5. **En cas de fuite** (clé USB perdue, clé privée publiée) : créez une nouvelle paire de clés et réinstallez tous les postes. L'ancienne clé ne fonctionnera plus dès que les postes élèves auront la nouvelle clé publique.

### Comment les clés sont gérées

**Première installation de l'établissement.** Sur le premier poste prof, double-cliquez sur `install_veyon_profs.bat`. Comme la clé USB ne contient encore aucune clé privée, le script :

1. installe Veyon avec la console Master ;
2. crée la paire de clés `profs` (`veyon-cli authkeys create profs`) ;
3. copie la clé publique dans `config\cles_eleves` et `config\cles_profs`, et la clé privée dans `config\cles_profs`, **sur la clé USB** ;
4. retire de la clé USB les anciennes clés publiques (kit d'origine, ancienne paire), pour qu'elles ne soient pas installées sur les élèves.

**Postes profs suivants (autres salles).** Avec la même clé USB, le script détecte la clé privée et la copie sur le poste : tous les postes profs ont les mêmes clés. Rien d'autre à faire.

**Postes élèves.** `install_veyon_eleves.bat` installe la clé publique de la clé USB. Lancez-le toujours **après** le premier poste prof.

À savoir :

- La clé USB contient la clé privée dès la première installation : rangez-la en lieu sûr. Pour installer les élèves, vous pouvez utiliser une copie de la clé USB **sans** le dossier `config\cles_profs\keys\private`.
- Si la clé USB contient des clés publiques mais pas la clé privée, le script prof demande confirmation avant de créer une **nouvelle** paire (les postes élèves déjà installés devront alors être mis à jour avec `maj_cles_eleves.bat`).
- Si une paire `profs` existe déjà sur le poste prof, elle est réutilisée et copiée sur la clé USB.
- Le nom de la paire est toujours `profs`. Sauvegardez la clé USB : sans la clé privée, il faudra créer une nouvelle paire et mettre à jour tous les postes élèves.
- Création manuelle possible (rarement utile) : `"C:\Program Files\Veyon\veyon-cli.exe" authkeys create profs`, puis copier les fichiers `key` dans les trois dossiers ci-dessus.

---

## Utilisation

Lancez chaque script par un **double-clic**, depuis le dossier qui contient les scripts (une clé USB, par exemple). Windows demande alors les droits administrateur : acceptez.

### 1. Postes élèves : `install_veyon_eleves.bat`

1. Lancez le script en administrateur.
2. Le script demande la salle du poste (par exemple `S12`). Les caractères autorisés sont les lettres sans accent, les chiffres, l'espace, le point, `-` et `_`.
   - **Premier poste** : vous tapez le nom de la salle.
   - **Postes suivants** : le script liste les salles déjà présentes dans `postes.csv`. **Entrée** garde la salle précédente ; sinon tapez une autre salle, existante ou nouvelle.
3. Le poste reçoit automatiquement un nom dans Veyon : `S12-PC01`, puis `S12-PC02` au poste suivant, et ainsi de suite. **Chaque salle a sa propre numérotation.** Le nom Windows de l'ordinateur ne change pas.
4. Un écran **vert** confirme que tout s'est bien passé. Un écran **rouge** indique l'étape qui a échoué et l'emplacement du journal.

Fonctionnement de la numérotation :

- Dans la salle choisie, le script prend le numéro suivant le plus grand déjà utilisé.
- Si vous réinstallez un poste déjà présent dans le CSV, il garde son nom et sa salle. Pour le changer de salle, supprimez sa ligne dans `postes.csv` puis relancez le script.
- **Plusieurs salles, une seule clé USB** : un seul `postes.csv` peut contenir toutes les salles. Il n'y a rien à renommer en passant d'une salle à l'autre.
- **Une clé USB (ou un dossier) par salle** fonctionne aussi : le script d'import retrouve tous les fichiers `postes*.csv`. Évitez toutefois deux clés pour la même salle, sinon les numéros se chevaucheront (`S12-PC01` en double) ; l'import vous avertit dans ce cas.

#### Mettre à jour les clés d'un poste élève déjà installé : `maj_cles_eleves.bat`

Si la paire de clés change (nouvelle clé, fuite, clé du kit remplacée), il n'est pas nécessaire de réinstaller les postes élèves : lancez `maj_cles_eleves.bat` en administrateur sur chacun. Le script copie la clé publique de `config\cles_eleves`, **supprime les anciennes clés publiques** (elles donneraient encore accès à qui détient l'ancienne clé privée), redémarre le service et vérifie le résultat. Le nom du poste et `postes.csv` ne sont pas modifiés.

### 2. Postes profs : `install_veyon_profs.bat`

1. **Double-cliquez** sur le script et acceptez la fenêtre Windows qui demande les droits administrateur (le script la demande tout seul).
2. Première installation : les clés sont créées et copiées sur la clé USB (voir plus haut). Postes suivants : les clés de la clé USB sont utilisées.
3. Écran vert : Veyon Master est installé. Faites ensuite le test final : Veyon Configurator → *Authentification* → **Tester**.

### 3. Liste des postes sur le poste prof : `importer_postes_veyon.bat`

1. Une fois les postes élèves installés, branchez la clé USB sur le poste prof.
2. Lancez `importer_postes_veyon.bat` en administrateur.
3. Le script cherche **tous les fichiers `postes*.csv`** du dossier et de ses sous-dossiers, et les rassemble. Il affiche le nombre de postes par fichier, puis les salles concernées.
4. Choisissez :
   - **`A` – Ajouter / mettre à jour** : seules les salles présentes dans les CSV sont remplacées. Les autres salles déjà dans Veyon sont conservées. C'est le choix habituel.
   - **`R` – Remplacer tout** : la liste actuelle de Veyon est entièrement effacée, puis remplacée par les CSV.
   - **`Q` – Quitter** sans rien changer.
5. Ouvrez **Veyon Master** et cochez la salle : les postes apparaissent avec leur nom (`S12-PC01`…). Chaque salle est un emplacement distinct dans la liste de gauche.

Exemple d'organisation avec une salle par dossier (la solution « un seul `postes.csv` pour toutes les salles » fonctionne aussi) :

```
CLE_USB\
├─ importer_postes_veyon.bat
├─ S12\  (scripts + postes.csv de la salle 12)
└─ S14\  (scripts + postes.csv de la salle 14)
```

> Un même poste (même nom Windows) présent dans plusieurs CSV n'est importé qu'une fois : c'est la première ligne trouvée qui compte. S'il y a plusieurs postes profs, lancez l'import sur chacun d'eux.

---

## Dépannage

| Problème | Piste |
|---|---|
| Écran rouge « Ce script doit être lancé en tant qu'administrateur » | Clic droit → *Exécuter en tant qu'administrateur*. |
| Écran rouge « ECHEC : … » | Ouvrez le journal `logs\NOM-DU-PC.log` sur la clé USB. |
| Veyon Master n'affiche pas un écran (accès refusé) | La clé publique du poste élève ne va pas avec la clé privée du poste prof. Recopiez les clés, ou réimportez-les dans Veyon Configurator. |
| Un poste reste injoignable | Faites `ping NOM-DU-PC` depuis le poste prof. Sans serveur DNS, utilisez l'adresse IP du poste (IP fixe conseillée). |
| Allumer les postes à distance | Il faut l'adresse MAC du poste dans Veyon et le *Wake on LAN* activé dans le BIOS. |

---

## Crédits

- Kit et procédure d'origine : **Julien Delmas**, [blog.juliendelmas.fr](https://blog.juliendelmas.fr/?veyon-l-application-libre-et-gratuite-de-supervision-des-ordinateurs-des-eleves).
- Veyon : [veyon.io](https://veyon.io), logiciel libre sous licence GPL v2.
