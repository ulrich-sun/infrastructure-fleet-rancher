# Cinq clusters K3s avec Terraform et Terragrunt

## Structure DRY

```text
k3s-terraform/
|-- root.hcl
|-- modules/
|   `-- k3s-clusters/
|       |-- main.tf
|       |-- variables.tf
|       |-- outputs.tf
|       `-- versions.tf
`-- live/
    `-- development/
        `-- terragrunt.hcl
```

- `modules/k3s-clusters` contient toute l'infrastructure reutilisable.
- `root.hcl` centralise le provider AWS, le profil, la region, les tags et le backend.
- `live/development/terragrunt.hcl` ne contient que les valeurs de l'environnement.

## Prerequis

Installer Terraform, Terragrunt, AWS CLI, OpenSSH et kubectl. Pour une execution
locale, definir le profil AWS et le bucket de state :

```powershell
$env:AWS_PROFILE = "ccapay"
$env:TF_STATE_BUCKET = "nom-unique-du-bucket-terraform-state"
```

Avant le plan, remplacer `admin_cidr` dans
`live/development/terragrunt.hcl` par votre IP publique suivie de `/32`.

## Deploiement

```powershell
cd S:\14082026\k3s-terraform\live\development
terragrunt init
terragrunt validate
terragrunt plan
terragrunt apply
```

## Connexion

La cle privee, la cle publique et le script PowerShell seront places dans :

```text
live/development/generated/
```

La cle privee est generee dans le format OpenSSH compatible avec les cles
ED25519, sous le nom `development-k3s-terraform.pem`. L'extension `.pem` est
conservee pour faciliter son identification. La cle publique correspondante
conserve l'extension `.pub`.

Apres le deploiement :

```powershell
cd S:\14082026\k3s-terraform\live\development
.\generated\fetch-kubeconfigs.ps1
$key = ".\generated\development-k3s-terraform.pem"
ssh -i $key ubuntu@ADRESSE_IP_DU_CLUSTER
$env:KUBECONFIG = ".\generated\kubeconfigs\k3s-cluster-01.yaml"
kubectl get nodes
```

## Ajouter un environnement

Copier uniquement `live/development/terragrunt.hcl` vers, par exemple,
`live/production/terragrunt.hcl`, puis changer les inputs propres a cet
environnement. Le code Terraform n'est pas duplique.

## Backend et GitHub Actions

GitHub heberge le code et execute la CI/CD. Le state est conserve dans un bucket
S3 chiffre avec verrouillage natif S3 (`use_lockfile = true`). Le bucket doit
avoir le versioning active et ne doit pas etre detruit avec la stack K3s.

Configurer dans `Settings > Secrets and variables > Actions > Variables` :

- `AWS_ROLE_ARN` : ARN du role IAM assumable par GitHub OIDC ;
- `TF_STATE_BUCKET` : nom du bucket S3 de state.

Le role doit faire confiance au provider OIDC
`https://token.actions.githubusercontent.com` et disposer des permissions sur
la stack ainsi que `s3:ListBucket`, `s3:GetObject`, `s3:PutObject` et
`s3:DeleteObject` pour le state et son fichier `.tflock`.

Deux workflows sont disponibles dans l'onglet Actions :

- `K3s - Plan and Apply` pour creer ou mettre a jour la stack ;
- `K3s - Destroy` pour la detruire. Il exige la confirmation `DESTROY` et utilise
  l'environnement GitHub `development-destroy`, sur lequel une approbation est
  fortement recommandee.

Apres un apply CI, l'artefact contenant la cle SSH et le script de connexion est
conserve pendant un jour. Son acces doit etre limite aux administrateurs du depot.

La cle privee SSH est aussi contenue dans le state Terraform : le bucket S3 et
ses autorisations IAM doivent etre strictement proteges.
