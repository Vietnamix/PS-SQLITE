BeforeAll {
    . "$PSScriptRoot\..\Contexte.ps1"
    if (!('PublicationFiabilite' -as [type])) {
        # Suspendre le thread qui publie la fin pendant la remise de la continuation au contexte.
        Add-Type -TypeDefinition @'
using System.Threading;
using System.Threading.Tasks;
public sealed class PublicationFiabilite : SynchronizationContext {
    public readonly ManualResetEventSlim Publiee = new ManualResetEventSlim();
    public readonly ManualResetEventSlim Suite = new ManualResetEventSlim();

    public void Observer(Task tache) {
        var precedent = Current;
        SetSynchronizationContext(this);
        try { tache.GetAwaiter().OnCompleted(delegate {}); }
        finally { SetSynchronizationContext(precedent); }
    }

    public override void Post(SendOrPostCallback rappel, object etat) {
        Publiee.Set();
        Suite.Wait(15000);
        base.Post(rappel, etat);
    }
}
'@
    }
}

Describe 'Interruption entre deux travaux de la même session' {
    It 'ne confirme pas une interruption sur un travail déjà terminé quand le suivant attend' {
        $s=[PsSqlite.Session]::new((Join-Path $TestDrive 'file.sqlite'),$false,$true)
        $fin=[PublicationFiabilite]::new()
        try {
            # Inscrire la continuation avant que le thread propriétaire puisse démarrer.
            $verrou=[PsSqlite.Session].GetField('verrou',[Reflection.BindingFlags]'NonPublic,Instance').GetValue($s)
            [Threading.Monitor]::Enter($verrou)
            try {
                $premier=$s.Lancer('SELECT 1',$null,$null,1)
                $fin.Observer($premier)
            } finally { [Threading.Monitor]::Exit($verrou) }
            $fin.Publiee.Wait(10000) | Should -BeTrue
            $premier.IsCompleted | Should -BeTrue
            $suivant=$s.Lancer('SELECT 2',$null,$null,1)
            $suivant.IsCompleted | Should -BeFalse
            $s.Interrompre() | Should -BeFalse
            $fin.Suite.Set()
            ($suivant.GetAwaiter().GetResult() | ConvertFrom-Json).jeux[0].lignes[0][0] | Should -Be 2
        } finally {
            $fin.Suite.Set()
            $s.Dispose()
            $fin.Publiee.Dispose()
            $fin.Suite.Dispose()
        }
    }
}
