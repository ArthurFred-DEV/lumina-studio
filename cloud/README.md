# Lúmina Studio hospedado

O servidor atende o aplicativo Dart e a API na mesma origem. A plataforma privada faz o login. Os registros do salão e as revisões anteriores ficam em D1. A demonstração do GitHub Pages não se conecta a este servidor.

## Testes e montagem

Com o SDK Dart e Node.js 22.17 ou superior, execute na raiz do repositório

```sh
dart pub get --enforce-lockfile
dart run tool/build.dart --hosted
node --test cloud/api.test.mjs
node cloud/build.mjs
```

O build incorpora os recursos de `build-hosted` no Worker em `cloud/dist/server/index.js`. Os arquivos de teste e a simulação SQLite em memória ficam fora do pacote. O código da instância privada é implantado por uma publicação independente da demonstração pública. A configuração da instância, os acessos e o banco não são distribuídos neste repositório.

## Contrato de hospedagem

- A entrada protegida do Sites identifica o usuário. O servidor usa apenas o identificador autenticado recebido do provedor para delimitar cada operação. Não exponha esse Worker por um endereço que aceite um identificador fornecido pelo cliente.
- Associe o D1 ao nome `DB`. Aplique as migrações em [drizzle](drizzle) em ordem de nome. Preserve as migrações aplicadas e adicione um novo arquivo para cada mudança.
- `GET /api/state` retorna o perfil, os cadastros e a revisão do salão. Quando o responsável ainda não criou seu salão, retorna `onboarding: true`.
- `POST /api/register` cria o salão e o primeiro profissional. `POST /api/check` grava, consulta e remove uma chave sintética em uma única transação. Os dois exigem autenticação e a origem do próprio aplicativo.
- Clientes, serviços, profissionais e reservas usam as rotas `clients`, `services`, `staff` e `bookings`. Use POST para criar e PUT ou DELETE com o identificador para editar ou excluir. O servidor obtém preço e duração do serviço e preserva os valores do atendimento enquanto não houver troca de serviço.
- As alterações exigem `If-Match` com a revisão entre aspas. Cada lote de escrita usa um identificador único e uma atualização condicional. Um conflito retorna 409. Atualize a agenda e confira antes de repetir.
- `PUT /api/profile` edita o salão. `POST /api/restore` recebe a revisão anterior solicitada e restaura em uma transação os dados do perfil e as quatro coleções. Somente versões criadas pelo servidor para o próprio salão podem ser restauradas.

## Operação do piloto

As dez últimas versões ficam no mesmo banco. Um contato excluído ainda pode estar nas cópias anteriores até sua substituição. A exportação JSON contém dados pessoais do estado atual. Mantenha o arquivo privado. A interface restaura as versões armazenadas no servidor e não importa arquivos externos.

A interface lê o salão inteiro a cada sincronização. Para evitar instantâneos excessivos o servidor interrompe novas alterações quando o estado a copiar excede 1.750.000 bytes em UTF-8. Para uso em maior escala, planeje paginação e histórico incremental antes de atingir esse volume. A agenda usa datas e horas locais do salão entre 08:00 e 20:00, em intervalos de 15 minutos. O financeiro representa o valor dos atendimentos e não confirma recebimento de dinheiro.

Antes de atender clientes em produção, faça um ensaio com dados fictícios. Teste conflitos em duas abas, conclua uma reserva, altere o preço do serviço, confirme a conservação do valor anterior no relatório e restaure uma versão. Para continuidade em caso de perda do banco, é necessário definir e validar uma recuperação externa à instância.
