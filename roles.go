package mmoney

import (
	"net/http"

	client "github.com/localitas/localitas-go"
)

// roleSpec is what the app asks the cluster's admin for, its roles.json:
// its sync lists the people and reads each one's Monarch login as them.
var roleSpec = client.RoleSpec{Roles: []client.RoleRequest{{
	Name:         "sync",
	Description:  "The scheduled sync lists the people and reads each one's Monarch login as that person",
	Level:        client.ScopeWrite,
	ActsForUsers: true,
	Jobs:         []string{"sync-accounts"},
	Opens:        []string{"users"},
}}}

func HandleRoles(w http.ResponseWriter, r *http.Request) {
	roleSpec.ServeHTTP(w, r)
}
