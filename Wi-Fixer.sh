#!/bin/bash

# Definition nom du réseau.
NOM_RESEAU="r36s"
# Definition du mot de passe.
MOT_DE_PASSE="12345678"

echo "=== Créateur de point d'acces Wi-Fi pour r36s ==="

# Récupère le nom matériel reseau et de son nom.
recuperer_modele_materiel() {
    local iface="$1"
    local sys_dev="/sys/class/net/$iface/device"
    local pci_slot=""
    local usb_id=""
    local modele=""

    # Cas 1 : périphérique PCI / PCIe (carte Wi-Fi interne).
    if [ -f "$sys_dev/uevent" ]; then
        pci_slot=$(awk -F= '/^PCI_SLOT_NAME=/{print $2}' "$sys_dev/uevent")
        if [ -n "$pci_slot" ] && command -v lspci >/dev/null 2>&1; then
            modele=$(lspci -s "$pci_slot" 2>/dev/null | sed -E 's/^[^:]+: //')
        fi
    fi

    # Cas 2 : périphérique USB (clé / dongle Wi-Fi).
    if [ -z "$modele" ] && [ -L "$sys_dev" ]; then
        local real_path=""
        real_path=$(readlink -f "$sys_dev")
        if command -v lsusb >/dev/null 2>&1; then
            local vid="" pid=""
            vid=$(cat "$(dirname "$real_path")/idVendor" 2>/dev/null)
            pid=$(cat "$(dirname "$real_path")/idProduct" 2>/dev/null)
            if [ -n "$vid" ] && [ -n "$pid" ]; then
                modele=$(lsusb -d "${vid}:${pid}" 2>/dev/null | sed -E 's/^Bus [0-9]+ Device [0-9]+: ID [0-9a-fA-F:]+ //')
            fi
        fi
    fi

    # Si aucun nom matériel n'a pu être détecter.
    if [ -z "$modele" ]; then
        modele="Matériel Wi-Fi non identifié"
    fi

    echo "$modele"
}

# Scanne les interfaces Wi-Fi et demande à l'utilisateur de choisir.
choisir_interface_wifi() {
    local -a interfaces=()
    local -a modeles=()
    local ligne=""
    local dev=""
    local type_dev=""
    local i=0
    local choix=""

    # Liste les interfaces de type wifi reconnues par NetworkManager
    while IFS=: read -r dev type_dev; do
        if [ "$type_dev" = "wifi" ] && [ -n "$dev" ]; then
            interfaces+=("$dev")
            modeles+=("$(recuperer_modele_materiel "$dev")")
        fi
    done < <(nmcli -t -f DEVICE,TYPE device 2>/dev/null)

    if [ "${#interfaces[@]}" -eq 0 ]; then
        echo "Aucune interface Wi-Fi détectée." >&2
        return 1
    fi

    echo "Interfaces Wi-Fi détectées :"
    for i in "${!interfaces[@]}"; do
        echo "$((i + 1)): ${interfaces[$i]} (${modeles[$i]})"
    done

    while true; do
        read -r -p "Choisir l'interface : " choix
        if [[ "$choix" =~ ^[0-9]+$ ]] && [ "$choix" -ge 1 ] && [ "$choix" -le "${#interfaces[@]}" ]; then
            INTERFACE_CHOISIE="${interfaces[$((choix - 1))]}"
            echo "Interface sélectionnée : $INTERFACE_CHOISIE (${modeles[$((choix - 1))]})"
            return 0
        fi
        echo "Choix invalide. Entrez un numéro entre 1 et ${#interfaces[@]}."
    done
}

# Fonction de verification de l'existence du profil Wi-Fi, et propose de le créer s'il est absent.
verifier_ou_creer_profil() {
    local nom_profil="$1"     # Nom de la connexion NetworkManager / SSID.
    local mot_de_passe="$2"   # Mot de passe du point d'accès.
    local iface_wifi="$3"     # Interface Wi-Fi sélectionnée par l'utilisateur.
    local reponse=""          # Variable pour stocker la réponse de l'utilisateur (O/N).

    # Vérifie si un profil portant ce nom existe déjà dans NetworkManager.
    # -g NAME affiche uniquement les noms de profils.
    # -x assure une correspondance exacte sur toute la ligne avec grep.
    if nmcli -g NAME connection show | grep -qx "$nom_profil"; then
        echo "Le profil '$nom_profil' existe déjà."
        return 0
    fi

    echo "Le profil Wi-Fi '$nom_profil' n'existe pas encore."
    # Demande laccord de lutilisateur sur une seule ligne (-p) et lit un caractère (-n 1).
    read -r -n 1 -p "Voulez-vous créer le point d'accès '$nom_profil' maintenant ? (O/N) : " reponse
    echo "" #Retour à la ligne propre après la saisie d'un seul caractère.

    # Compare la réponse en ignorant la casse (o, O, n, N).
    case "$reponse" in
        [oO])
            echo "Création du profil point d'accès '$nom_profil'..."
            # Création dun profil WI-FI en mode point daccès (ap).

            # Création et configuration du nouveau réseau.
            if nmcli connection add type wifi ifname "$iface_wifi" con-name "$nom_profil" autoconnect no ssid "$nom_profil" \
                mode ap \
                ipv4.method shared \
                wifi-sec.key-mgmt wpa-psk \
                wifi-sec.psk "$mot_de_passe"; then
                echo "Profil '$nom_profil' créé avec succès."
                return 0
            else
                echo "Échec de la création du profil '$nom_profil'." >&2
                return 1
            fi
            ;;
        [nN])
            echo "Création annulée par l'utilisateur."
            return 1
            ;;
        *)
            # Gestion de toute autre touche (Comme: entrée, espace, autre lettre) par sécurité.
            echo "Réponse invalide ('$reponse'). Utilisez O pour Oui ou N pour Non."
            return 1
            ;;
    esac
}

# Verification de l'état du réseau.
if nmcli connection show --active | grep -q "$NOM_RESEAU"; then
    echo "Le réseau est deja actif. Désactivation en cours..."
    # Extincion du réseau.
    nmcli connection down "$NOM_RESEAU"
    echo "Le reseau Wi-Fi r36s est desormais éteint."
else
    echo "Réinitialisation de NetworkManager..."
    # Réactivation de NetworkManager.
    sudo systemctl restart NetworkManager
    # Simple temporisation de 2s.
    sleep 2

    INTERFACE_CHOISIE=""
    if ! choisir_interface_wifi; then
        echo "Arrêt du script."
        exit 1
    fi

    # Vérifie si le profil existe et propose de le créer avant d'appliquer la configuration.
    if ! verifier_ou_creer_profil "$NOM_RESEAU" "$MOT_DE_PASSE" "$INTERFACE_CHOISIE"; then
        echo "Arrêt du script."
        exit 1
    fi

    # Associe le profil existant ou nouvellement créé à l'interface choisie.
    nmcli connection modify "$NOM_RESEAU" connection.interface-name "$INTERFACE_CHOISIE"
    
    echo "Destruction du mode Mixte (Désactivation des PMF)..."
    #Le 1 = Désactiver les PMF (Bloque définitivement le WPA3 sur le reseau crée).
    nmcli connection modify "$NOM_RESEAU" 802-11-wireless-security.pmf 1
    
    # Forcer le chiffrement AES standard du WPA2 (CCMP).
    nmcli connection modify "$NOM_RESEAU" 802-11-wireless-security.pairwise ccmp
    nmcli connection modify "$NOM_RESEAU" 802-11-wireless-security.group ccmp
    
    # Configuration du reseau au protocole WPA2.
    
    # Utilisation de la metode PSK.
    nmcli connection modify "$NOM_RESEAU" 802-11-wireless-security.key-mgmt wpa-psk
    # Force le protocole RSN (standard WPA2).
    nmcli connection modify "$NOM_RESEAU" 802-11-wireless-security.proto rsn
    # Meise a joure du mot de passe du réseau WI-FI.
    nmcli connection modify "$NOM_RESEAU" 802-11-wireless-security.psk "$MOT_DE_PASSE"
    
    echo "Demarrage du point d'accès r36s..."
    # Commande de demarrage du point d'accer post-configuration.
    if nmcli connection up "$NOM_RESEAU"; then
        echo "Réseau actif."
    else
        echo "Échec du démarrage du point d'accès '$NOM_RESEAU'." >&2
        exit 1
    fi
fi
