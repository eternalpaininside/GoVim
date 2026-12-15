package realistic

import "testing"

func TestWorkloadConfig_Validate(t *testing.T) {
	tests := []struct {
		name    string
		modify  func(*WorkloadConfig)
		wantErr bool
	}{
		{
			name:   "default",
			modify: func(c *WorkloadConfig) {},
		},
		{
			name: "invalid min clients",
			modify: func(c *WorkloadConfig) {
				c.MinClients = 0
			},
			wantErr: true,
		},
		{
			name: "invalid max clients",
			modify: func(c *WorkloadConfig) {
				c.MaxClients = c.MinClients - 1
			},
			wantErr: true,
		},
		{
			name: "invalid min duration",
			modify: func(c *WorkloadConfig) {
				c.MinPhaseDuration = 0
			},
			wantErr: true,
		},
		{
			name: "invalid max duration",
			modify: func(c *WorkloadConfig) {
				c.MaxPhaseDuration = c.MinPhaseDuration - 1
			},
			wantErr: true,
		},
		{
			name: "equal bounds",
			modify: func(c *WorkloadConfig) {
				c.MaxClients = c.MinClients
				c.MaxPhaseDuration = c.MinPhaseDuration
			},
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			config := DefaultWorkloadConfig()
			tt.modify(&config)

			err := config.Validate()

			if (err != nil) != tt.wantErr {
				t.Fatalf("unexpected validation result: %v", err)
			}
		})
	}
}
