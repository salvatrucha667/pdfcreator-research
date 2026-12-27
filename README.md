# PDFCreator : matériel de recherche

Règles de détection, scripts et indicateurs associés à deux rapports sur PDFCreator Free 6.3.1. Diffusion libre (TLP:CLEAR).

## Partie 1 : analyse d'un installeur classé PUP (RPT-2026-001)

Porte sur l'installeur **authentique** de l'éditeur, qui n'est pas un malware.

| Fichier | Contenu |
| --- | --- |
| [`pdfcreator-stack.yml`](partie-1-pup/pdfcreator-stack.yml) | Cinq règles Sigma couvrant PDFCreator et PDF Architect |
| [`pdfcreator-stack.ps1`](partie-1-pup/pdfcreator-stack.ps1) | Inventaire (`-Audit`) et retrait sur tous les profils |

Sans `-Audit`, le script désinstalle les logiciels et supprime leurs résidus. Commencer par `-Audit` ou `-WhatIf`, sur un poste pilote.

## Partie 2 : compromission de la supply chain (RPT-2026-002)

Porte sur l'installeur **piégé**, distribué du 20 au 23 novembre 2026.

| Fichier | Contenu |
| --- | --- |
| [`sigma.yml`](partie-2-supply-chain/sigma.yml) | Quatre règles Sigma : tâche masquée, modules Python, suppression de la valeur `SD`, domaine C2 |
| [`hunt-hidden-tasks.ps1`](partie-2-supply-chain/hunt-hidden-tasks.ps1) | Recherche en lecture seule des tâches planifiées masquées |
| [`rpt-2026-002.stix.json`](partie-2-supply-chain/rpt-2026-002.stix.json) | Bundle STIX 2.1 : indicateurs, relations et techniques |
| [`attack-layer.json`](partie-2-supply-chain/attack-layer.json) | Couche pour MITRE ATT&CK Navigator |

Le bundle contient aussi des fichiers légitimes de référence, à ne pas bloquer. Ne jamais bloquer `cloudfront.net` en entier, seulement le sous-domaine indiqué.

Aucun échantillon malveillant n'est hébergé dans ce dépôt.

Auteur : salvatrucha667 · Licence : [MIT](LICENSE)
