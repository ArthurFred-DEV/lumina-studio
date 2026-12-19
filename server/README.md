# Lúmina Studio · API

Uma conta administra um salão. A aplicação resolve a identidade pela sessão HTTP e carrega apenas os profissionais, clientes, serviços e reservas daquele salão.

> **English** · A Spring Boot API with session-based sign-in, tenant-scoped JDBC queries, appointment snapshots and serialized writes per salon. The integration suite exercises concurrent requests and reopening the same H2 file after a restart.

## Rodar o servidor

Use JDK 21 ou superior e Maven 3.9 ou superior. Na pasta `server`, execute os comandos abaixo.

```sh
mvn -B verify
java -jar target/lumina-server.jar
```

A API responde em [127.0.0.1:8080](http://127.0.0.1:8080/). Para incluir a interface no JAR, compile o cliente Dart em modo conectado antes de executar o Maven conforme o [guia do projeto](../README.md). A compilação deve gerar `../build/index.html`. A API funciona mesmo sem os arquivos do cliente.

O servidor cria o banco na primeira execução. Um reinício preserva os cadastros e as reservas. As sessões ficam em memória, portanto é preciso entrar novamente.

| Variável | Padrão | Efeito |
| --- | --- | --- |
| `LUMINA_BIND` | `127.0.0.1` | Endereço em que o servidor escuta |
| `PORT` | `8080` | Porta HTTP |
| `LUMINA_DB` | `./data/lumina` | Caminho-base do arquivo H2, sem sufixo |
| `LUMINA_UI` | Interface embutida no JAR | Caminho opcional para uma pasta pública que contém somente o cliente compilado |
| `LUMINA_SECURE` | `false` | Ativa o atributo `Secure` no cookie de sessão quando há HTTPS |

Os caminhos relativos partem da pasta de onde o processo foi iniciado.

## Fluxo da API

O cliente envia JSON com `Content-Type: application/json` e mantém o cookie de sessão `LUMINA_SESSION`. As operações de escrita bem-sucedidas devolvem HTTP 204 sem corpo. Após cada alteração, consulte `GET /api/state` para obter os IDs e o estado atualizado.

| Método e caminho | Corpo e comportamento |
| --- | --- |
| `POST /api/register` | `salon`, `name`, `email`, `password`. Cria o salão, a conta e o primeiro profissional. Inicia a sessão. |
| `POST /api/login` | `email`, `password`. Abre uma nova sessão para a conta. |
| `POST /api/logout` | Sem corpo. Invalida a sessão atual. |
| `GET /api/state` | Devolve o nome do salão em `salon`, o nome do titular em `name`, seu `email` e quatro listas de registros. |

O e-mail é único entre contas. A senha deve ter pelo menos oito caracteres e no máximo 72 bytes em UTF-8. O banco armazena o resultado do BCrypt. O cookie usa `HttpOnly` e `SameSite=Strict`. A sessão expira após oito horas de inatividade.

Para cada recurso, use `POST /api/{recurso}` para criar, `PUT /api/{recurso}/{id}` para substituir os campos editáveis e `DELETE /api/{recurso}/{id}` para excluir. O servidor determina os IDs e o salão.

| Recurso | Campos editáveis |
| --- | --- |
| `staff` | `name` e `role` |
| `clients` | `name` e `phone`, com telefone opcional |
| `services` | `name`, `minutes` e `priceCents` em centavos inteiros de 0 a 99.999.999 |
| `bookings` | `staffId`, `clientId`, `serviceId`, `date`, `time` e `status` |

Exemplo de corpo para criar uma reserva. Substitua os três IDs pelos de sua própria conta.

```json
{
  "staffId": 1,
  "clientId": 2,
  "serviceId": 3,
  "date": "2028-02-29",
  "time": "14:30",
  "status": "scheduled"
}
```

Falhas de validação retornam HTTP 400. A API usa 401 para sessão ausente ou credenciais incorretas, 403 para origem recusada, 404 para IDs ausentes no salão e 409 para conflito de horário, e-mail em uso ou exclusão de cadastro vinculado. Um exemplo de resposta de conflito é `{"error":"Este profissional já tem um atendimento nesse horário."}`.

## Como evitar duas reservas para a mesma vaga

Considere duas recepcionistas que tentam registrar um atendimento de 60 minutos às 9h e outro às 9h15 para a mesma profissional.

1. A primeira transação obtém um bloqueio na linha do salão com `SELECT ... FOR UPDATE`. A segunda aguarda nesse mesmo ponto.
2. [SalonStore](src/main/java/app/lumina/SalonStore.java) verifica os vínculos, lê preço e duração e consulta sobreposições no mesmo dia. A primeira gravação confirma a reserva.
3. Com isolamento `READ_COMMITTED`, a segunda transação já enxerga a primeira reserva. Ela recebe HTTP 409. Uma reserva às 10h seria válida porque o fim do intervalo é exclusivo.

Todas as operações de agenda e catálogo passam pelo bloqueio, inclusive a leitura conjunta das listas. Salões distintos usam linhas distintas. As chaves estrangeiras compostas em [schema.sql](src/main/resources/schema.sql) exigem que a reserva e seus três vínculos pertençam ao mesmo salão.

- Os horários são locais, de 08:00 a 20:00, em passos de 15 minutos. Um serviço dura de 15 a 240 minutos e precisa terminar até as 20:00.
- As situações `scheduled` e `completed` ocupam a vaga. A situação `cancelled` libera o horário e preserva o histórico.
- O preço e a duração ficam gravados na reserva. Editar o catálogo ou remarcar uma reserva preserva os valores originais. Trocar o serviço selecionado aplica os valores atuais do novo serviço.
- Para excluir um profissional, cliente ou serviço vinculado, é preciso tratar as reservas correspondentes, inclusive as canceladas. A exclusão de uma reserva remove seu histórico.

## Verificação e limites

`mvn verify` executa os [testes de entrada](src/test/java/app/lumina/InputTest.java), os [testes HTTP com sessões independentes](src/test/java/app/lumina/SalonHttpTest.java) e a [reinicialização com H2 em pasta temporária](src/test/java/app/lumina/RestartTest.java). Os testes usam dados fictícios e portas livres.

O projeto atende uma instância de aplicação com um arquivo H2 local. Um único usuário administra cada salão. O modelo não inclui cobrança de assinaturas, recuperação de senha ou convites de equipe. A leitura do estado completo e a serialização por salão priorizam simplicidade em agendas pequenas. Para uma operação comercial, ainda faltam controles de tentativas de login, política de recuperação de dados, monitoramento e uma implantação HTTPS com sessões configuradas para esse ambiente.
